import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../art/camp_palette.dart';
import '../../art/camp_tile_art.dart';
import '../../art/empty_plot_art.dart';
import '../../art/tile_warmup.dart';
import '../../meta/camp_theme.dart';
import 'board_fx.dart';
import '../merge_camp_controller.dart';

/// The 4x4 camp board: a clearing backdrop, one tappable cell per plot, the
/// effect layer on top and the danger glow around it.
class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.board,
    required this.theme,
    required this.fx,
    required this.onCellTap,
    required this.nextTier,
    this.cursor,
    this.guidedIndex,
    this.previewPlacement,
    this.axeMode = false,
    this.shiftMode = false,
    this.shiftTargets = const <int>{},
    this.animateArt = true,
    this.danger = false,
    this.pulseDanger = true,
    this.shakeSerial = 0,
    this.overlays = const <Widget>[],
  });

  final List<int?> board;
  final CampTheme theme;
  final BoardFx fx;
  final ValueChanged<int> onCellTap;

  /// Tier shown as a faint preview on a hovered empty plot.
  final int nextTier;
  final int? cursor;
  final int? guidedIndex;
  final List<MergeStep> Function(int)? previewPlacement;
  final bool axeMode;

  /// Shift picking: no placement preview, the cursor marks the picked camp.
  final bool shiftMode;

  /// Cells the picked camp can step onto, outlined while picking.
  final Set<int> shiftTargets;
  final bool animateArt;

  /// 13+ occupied cells: glowing red edge.
  final bool danger;
  final bool pulseDanger;

  /// Changing this value plays one short shake.
  final int shakeSerial;

  /// Banners stacked over the board (never take input).
  final List<Widget> overlays;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  int? _hovered;

  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    final theme = widget.theme;
    final fx = widget.fx;
    final cursor = widget.cursor;
    final axeMode = widget.axeMode;
    final animateArt = widget.animateArt;
    final nextTier = widget.nextTier;
    final danger = widget.danger;
    final pulseDanger = widget.pulseDanger;
    final shakeSerial = widget.shakeSerial;
    final overlays = widget.overlays;
    final onCellTap = widget.onCellTap;
    final target = widget.guidedIndex ?? _hovered ?? cursor;
    final steps = target == null || axeMode || widget.shiftMode
        ? const <MergeStep>[]
        : widget.previewPlacement?.call(target) ?? const <MergeStep>[];
    final merging = {for (final step in steps) ...step.absorbed};
    final resultTier = steps.isEmpty ? nextTier : steps.last.toTier;
    final palette = CampPalette.of(theme);
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final padding = math.max(8.0, side * 0.035);
        final inner = side - padding * 2;
        final gap = math.max(5.0, inner * 0.022);
        final geometry = BoardGeometry(side: inner, gap: gap);
        final borderWidth = math.max(2.0, side * 0.006);
        // The grid is inset by the border, so real tiles are a bit smaller
        // than geometry.cell; the warm-up must use their exact size.
        final tileCell = (inner - borderWidth * 2 - gap * 3) / 4;
        Widget content = Container(
          // Keeps the board element when the danger glow is added in front.
          key: const ValueKey('board-content'),
          width: side,
          height: side,
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(side * 0.07),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(palette.groundBoard, Colors.white, 0.08)!,
                palette.groundBoard,
                Color.lerp(palette.groundBoard, Colors.black, 0.12)!,
              ],
            ),
            border: Border.all(
              color: Color.lerp(palette.groundBoard, Colors.black, 0.25)!,
              width: borderWidth,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x47000000),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ValueListenableBuilder<Set<int>>(
                valueListenable: fx.hiddenCells,
                builder: (context, hidden, _) => GridView.builder(
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: board.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: BoardGeometry.columns,
                    crossAxisSpacing: gap,
                    mainAxisSpacing: gap,
                  ),
                  itemBuilder: (context, index) => _BoardCell(
                    tier: hidden.contains(index) ? null : board[index],
                    occupied: board[index] != null,
                    theme: theme,
                    palette: palette,
                    highlighted: cursor == index,
                    axeMode: axeMode,
                    animate: animateArt,
                    // The guided plot shows the tile being placed plus a
                    // badge with what it makes; hover previews show the result.
                    nextTier: index == target && widget.guidedIndex != index
                        ? resultTier
                        : nextTier,
                    guidedResultTier: widget.guidedIndex == index
                        ? resultTier
                        : null,
                    previewOrigin:
                        index == target && !axeMode && !widget.shiftMode,
                    previewMerge: merging.contains(index),
                    guided: widget.guidedIndex == index,
                    shiftTarget: widget.shiftTargets.contains(index),
                    previewChain: index == target ? steps.length : 0,
                    onHover: (hover) => setState(() {
                      if (hover) {
                        _hovered = index;
                      } else if (_hovered == index) {
                        _hovered = null;
                      }
                    }),
                    onTap: () => onCellTap(index),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                child: TileWarmup(cell: tileCell, theme: theme),
              ),
              Positioned.fill(
                child: BoardFxLayer(fx: fx, geometry: geometry, theme: theme),
              ),
              ...overlays,
            ],
          ),
        );
        content = Stack(
          clipBehavior: Clip.none,
          children: [
            if (danger)
              Positioned.fill(
                child: _DangerGlow(
                  key: const ValueKey('danger-vignette'),
                  palette: palette,
                  pulse: pulseDanger,
                  radius: side * 0.07,
                ),
              ),
            content,
          ],
        );
        // Always in the tree: a changing key here would remount the board
        // and the effect layer in the middle of their animations.
        content = _BoardShake(
          serial: shakeSerial,
          amplitude: side * 0.012,
          child: content,
        );
        return Center(child: content);
      },
    );
  }
}

class _BoardCell extends StatefulWidget {
  const _BoardCell({
    required this.tier,
    required this.occupied,
    required this.theme,
    required this.palette,
    required this.highlighted,
    required this.axeMode,
    required this.animate,
    required this.nextTier,
    required this.onTap,
    required this.onHover,
    this.previewOrigin = false,
    this.previewMerge = false,
    this.guided = false,
    this.shiftTarget = false,
    this.previewChain = 0,
    this.guidedResultTier,
  });

  /// Tier to draw, null for an empty (or momentarily covered) plot.
  final int? tier;

  /// Real board state, which decides the axe-mode look.
  final bool occupied;
  final CampTheme theme;
  final CampPalette palette;
  final bool highlighted;
  final bool axeMode;
  final bool animate;
  final int nextTier;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;
  final bool previewOrigin;
  final bool previewMerge;
  final bool guided;
  final bool shiftTarget;
  final int previewChain;

  /// On the guided practice plot: the tier the placement makes, shown as a
  /// badge next to the incoming tile (feature-quality-guideline-polish Q7).
  final int? guidedResultTier;

  @override
  State<_BoardCell> createState() => _BoardCellState();
}

class _BoardCellState extends State<_BoardCell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tier = widget.tier;
    final palette = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hover = true);
        widget.onHover(true);
      },
      onExit: (_) {
        setState(() => _hover = false);
        widget.onHover(false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final s = constraints.biggest.shortestSide;
            final radius = BorderRadius.circular(s * 0.2);
            return Stack(
              key: widget.highlighted
                  ? const ValueKey('keyboard-cursor')
                  : null,
              fit: StackFit.expand,
              children: [
                if (tier == null)
                  EmptyPlotArt(
                    theme: widget.theme,
                    highlighted: widget.highlighted && !widget.occupied,
                    axeMode: widget.axeMode,
                  )
                else
                  AnimatedScale(
                    scale: _hover && !widget.axeMode ? 1.04 : 1,
                    duration: const Duration(milliseconds: 120),
                    child: CampTileArt(
                      tier: tier,
                      theme: widget.theme,
                      animate: widget.animate,
                    ),
                  ),
                // Preview of the next tile (or its merge result) on the
                // hovered or keyboard-selected empty plot.
                if (tier == null &&
                    !widget.occupied &&
                    widget.previewOrigin &&
                    !widget.axeMode)
                  IgnorePointer(
                    key: const ValueKey('placement-preview'),
                    child: Padding(
                      padding: EdgeInsets.all(s * 0.1),
                      child: Opacity(
                        opacity: 0.5,
                        child: CampTileArt(
                          tier: widget.nextTier,
                          theme: widget.theme,
                          animate: false,
                          showBadge: false,
                        ),
                      ),
                    ),
                  ),
                if (widget.previewMerge ||
                    widget.guided ||
                    (widget.previewOrigin && widget.previewChain > 0))
                  IgnorePointer(
                    child: Semantics(
                      label: widget.guided
                          ? 'Place here: 3 tents make a ${MergeCampController.campTierName(widget.guidedResultTier ?? 2)}'
                          : widget.previewMerge
                          ? 'Will merge'
                          : 'Merge result tier ${widget.nextTier}, chain ${widget.previewChain}',
                      child: DecoratedBox(
                        key: ValueKey(
                          widget.guided ? 'guided-plot' : 'merge-preview',
                        ),
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          border: Border.all(color: palette.accent, width: 3),
                          color: palette.accent.withValues(alpha: 0.12),
                        ),
                        // Only a real chain gets a label; the result art
                        // already shows the tier (feature-quality-guideline-polish).
                        child: widget.previewOrigin && widget.previewChain > 1
                            ? Align(
                                alignment: Alignment.bottomCenter,
                                child: _ChainLabel(
                                  chain: widget.previewChain,
                                  palette: palette,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                // After the guided highlight, so the badge stays untinted.
                if (widget.guidedResultTier case final result?)
                  Align(
                    alignment: Alignment.bottomRight,
                    child: IgnorePointer(
                      child: Container(
                        key: const ValueKey('guided-result'),
                        width: s * 0.44,
                        height: s * 0.44,
                        margin: EdgeInsets.all(s * 0.06),
                        padding: EdgeInsets.all(s * 0.03),
                        decoration: BoxDecoration(
                          color: palette.panel,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: palette.accent,
                            width: math.max(2, s * 0.02),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: CampTileArt(
                          tier: result,
                          theme: widget.theme,
                          animate: false,
                          showBadge: false,
                        ),
                      ),
                    ),
                  ),
                if (widget.shiftTarget)
                  IgnorePointer(
                    child: DecoratedBox(
                      key: const ValueKey('shift-target'),
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          color: widget.occupied
                              ? palette.danger
                              : palette.accent,
                          width: math.max(3, s * 0.05),
                        ),
                        color:
                            (widget.occupied ? palette.danger : palette.accent)
                                .withValues(alpha: 0.18),
                      ),
                      // A camp standing there is cleared: say so without text.
                      child: widget.occupied
                          ? Center(
                              child: Icon(
                                Icons.close_rounded,
                                key: const ValueKey('shift-clear-mark'),
                                color: palette.danger,
                                size: s * 0.45,
                              ),
                            )
                          : null,
                    ),
                  ),
                if (widget.axeMode && widget.occupied)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        color: _hover
                            ? palette.danger.withValues(alpha: 0.28)
                            : null,
                        border: Border.all(
                          color: _hover
                              ? palette.danger
                              : const Color(0xFFFFD166),
                          width: math.max(2, s * 0.04),
                        ),
                      ),
                      child: _hover
                          ? Center(
                              child: Icon(
                                Icons.carpenter_rounded,
                                color: Colors.white,
                                size: s * 0.4,
                              ),
                            )
                          : null,
                    ),
                  ),
                if (widget.highlighted && widget.occupied)
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          color: Colors.white,
                          width: math.max(3, s * 0.06),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: palette.accent.withValues(alpha: 0.8),
                            blurRadius: s * 0.12,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Plays one short horizontal shake whenever [serial] changes.
class _BoardShake extends StatefulWidget {
  const _BoardShake({
    required this.serial,
    required this.amplitude,
    required this.child,
  });

  final int serial;
  final double amplitude;
  final Widget child;

  @override
  State<_BoardShake> createState() => _BoardShakeState();
}

class _BoardShakeState extends State<_BoardShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: 1,
  );

  @override
  void didUpdateWidget(_BoardShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.serial != oldWidget.serial && widget.serial > 0) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return Transform.translate(
          offset: Offset(
            math.sin(t * math.pi * 7) * widget.amplitude * (1 - t),
            0,
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Pulsing red/orange glow around the board while it is nearly full.
class _DangerGlow extends StatefulWidget {
  const _DangerGlow({
    super.key,
    required this.palette,
    required this.pulse,
    required this.radius,
  });

  final CampPalette palette;
  final bool pulse;
  final double radius;

  @override
  State<_DangerGlow> createState() => _DangerGlowState();
}

class _DangerGlowState extends State<_DangerGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
    value: 0.6,
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_DangerGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.pulse) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 0.6;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final v = Curves.easeInOut.transform(_controller.value);
          final danger = widget.palette.danger;
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: [
                BoxShadow(
                  color: danger.withValues(alpha: 0.35 + 0.4 * v),
                  blurRadius: 18 + 22 * v,
                  spreadRadius: 3 + 6 * v,
                ),
                BoxShadow(
                  color: const Color(0xFFFF9F43).withValues(alpha: 0.25 * v),
                  blurRadius: 40,
                  spreadRadius: 10 * v,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// "Chain xN" under a chain preview, or just "xN" when the cell is too
/// narrow, never wrapped, so the count stays visible. The text grows with
/// the cell: 11 px on phones up to 18 px on desktop boards
/// (feature-quality-guideline-polish Q3, Q8).
class _ChainLabel extends StatelessWidget {
  const _ChainLabel({required this.chain, required this.palette});

  final int chain;
  final CampPalette palette;

  static const double _padding = 3;

  /// 12% of the cell width, between 11 and 18 px.
  static double fontSizeFor(double cellWidth) =>
      cellWidth.isFinite ? (cellWidth * 0.12).clamp(11.0, 18.0) : 11.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final style = TextStyle(
          color: palette.textPrimary,
          fontSize: fontSizeFor(box.maxWidth),
          fontWeight: FontWeight.w800,
        );
        final long = 'Chain x$chain';
        final painter = TextPainter(
          text: TextSpan(text: long, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final fits = painter.width + _padding * 2 <= box.maxWidth;
        painter.dispose();
        return Container(
          color: palette.panel,
          padding: const EdgeInsets.symmetric(horizontal: _padding),
          child: Text(
            fits ? long : 'x$chain',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: style,
          ),
        );
      },
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../art/camp_palette.dart';
import '../../art/sticker_art.dart';
import '../../meta/camp_progress.dart';
import '../../meta/camp_theme.dart';
import '../../meta/missions.dart';
import '../../meta/stickers.dart';
import '../merge_camp_controller.dart';
import 'banners.dart';
import 'board_fx.dart';
import 'board_view.dart';
import 'camp_ui.dart';
import 'hud.dart';

/// Board 13+ cells full: danger glow.
const int dangerOccupied = 13;

/// Scale of the wide layout's side panels for a window [height]: 1 up to
/// 720 px, then growing with the height up to 1.5 (feature-large-screen-scale).
double wideSideScaleFor(double height) => (height / 720).clamp(1.0, 1.5);

/// Narrow layouts show the in-run goal line only when the board stays at
/// least this big with it in place (feature-run-goal).
const double _narrowGoalMinBoard = 200;

/// Height the narrow goal line takes from the board area (line + gap).
const double _narrowGoalHeight = 24;

/// Screen layout without game logic: wide (board centered between two side
/// panels) or narrow (stacked, phone portrait). All state comes in from
/// the screen, all actions go out through callbacks.
class CampHudLayout extends StatelessWidget {
  const CampHudLayout({
    super.key,
    required this.controller,
    required this.theme,
    required this.fx,
    required this.progress,
    required this.missions,
    required this.cursor,
    this.guidedIndex,
    this.onSkipPractice,
    this.coachHint,
    this.toolHint,
    required this.trailAxeMode,
    required this.shiftMode,
    required this.shiftFrom,
    required this.soundMuted,
    required this.loopingArt,
    required this.shakeSerial,
    required this.chainLength,
    required this.chainSerial,
    required this.discoveryTier,
    required this.discoverySerial,
    required this.toasts,
    required this.onCellTap,
    required this.onOpenAlbum,
    required this.onOpenDecor,
    required this.onOpenHelp,
    required this.onOpenDaily,
    required this.dailyOpen,
    required this.dailyTooltip,
    required this.onToggleSound,
    required this.onRestart,
    required this.onToggleTrailAxe,
    required this.onToggleShift,
    required this.onChainDone,
    required this.onDiscoveryDone,
    required this.onToastDone,
  });

  final MergeCampController controller;
  final CampTheme theme;
  final BoardFx fx;
  final CampProgress progress;
  final MissionBoard missions;
  final int? cursor;
  final int? guidedIndex;
  final VoidCallback? onSkipPractice;

  /// One-line next step shown on the board right after the practice merge.
  final String? coachHint;

  /// One-time Shift / Trail Axe hint (feature-tool-hints).
  final String? toolHint;
  final bool trailAxeMode;

  /// Shift is armed: the board waits for a camp to pick.
  final bool shiftMode;

  /// Camp picked for the Shift; its neighbor cells glow once it is set.
  final int? shiftFrom;
  final bool soundMuted;
  final bool loopingArt;
  final int shakeSerial;
  final int chainLength;
  final int chainSerial;
  final int discoveryTier;
  final int discoverySerial;
  final List<ToastMessage> toasts;
  final ValueChanged<int> onCellTap;
  final VoidCallback onOpenAlbum;
  final VoidCallback onOpenDecor;
  final VoidCallback onOpenHelp;
  final VoidCallback onOpenDaily;

  /// Today's Daily Camp is not rewarded yet (shows a dot on its button).
  final bool dailyOpen;
  final String dailyTooltip;
  final VoidCallback onToggleSound;
  final VoidCallback onRestart;
  final VoidCallback onToggleTrailAxe;
  final VoidCallback onToggleShift;
  final VoidCallback onChainDone;
  final VoidCallback onDiscoveryDone;
  final ValueChanged<ToastMessage> onToastDone;

  /// Narrowest window that still gets the wide layout. Short landscape
  /// windows such as the GamePix Small player (620 px) cannot fit the
  /// stacked layout, which pushed the board below the bottom edge.
  static const double wideMinWidth = 560;

  /// Wide when there is clearly more width than height (desktop, 16:9
  /// iframes, landscape phones).
  static bool isWide(BoxConstraints c) =>
      c.maxWidth >= wideMinWidth && c.maxWidth >= c.maxHeight * 1.25;

  @override
  Widget build(BuildContext context) {
    final palette = CampPalette.of(theme);
    return LayoutBuilder(
      builder: (context, constraints) => isWide(constraints)
          ? _buildWide(constraints, palette, loopingArt)
          : _buildNarrow(constraints, palette, loopingArt),
    );
  }

  /// The in-run goal line (feature-run-goal); none in guided practice.
  Widget? _goalLine(CampPalette palette) {
    if (guidedIndex != null) return null;
    return RunGoalLine(
      key: const ValueKey('run-goal'),
      palette: palette,
      label: controller.goalLabel,
      progress: controller.goalProgress,
    );
  }

  /// Caption strip just below the board, over the bottom sticker lane, so it
  /// never covers a plot (feature-quality-guideline-polish Q6). It takes taps
  /// on itself so they do not reach the sticker lane under it.
  Widget _captionBar(
    CampPalette palette,
    String text, {
    VoidCallback? onSkip,
    Key? key,
  }) {
    return Listener(
      key: key,
      behavior: HitTestBehavior.opaque,
      child: Material(
        color: palette.panel,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          // Text and a short Skip button share one row, so narrow boards
          // wrap the text only and the caption stays two or three lines.
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (onSkip != null) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Skip practice',
                  child: TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onSkip,
                    child: const Text('Skip'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Guided practice text: the tap and the rule it teaches. Practice always
  /// joins three tier-1 tents into tier 2.
  static final String guidedCaption =
      'Tap the glowing plot: 3 tents make a '
      '${MergeCampController.campTierName(2)}!';

  /// Sticker lanes open Decorate, except in guided practice (the first tap
  /// belongs to the board) and while a tool is picked (a missed edge tap
  /// must not drop it).
  VoidCallback? get _stickersTap =>
      guidedIndex == null && !shiftMode && !trailAxeMode ? onOpenDecor : null;

  /// The caption under the board, if any.
  Widget? _caption(CampPalette palette) {
    if (guidedIndex != null) {
      return _captionBar(palette, guidedCaption, onSkip: onSkipPractice);
    }
    if (coachHint != null) {
      return _captionBar(
        palette,
        coachHint!,
        key: const ValueKey('coach-hint'),
      );
    }
    if (toolHint != null) {
      return _captionBar(palette, toolHint!, key: const ValueKey('tool-hint'));
    }
    return null;
  }

  Widget _board(
    CampPalette palette,
    bool loopingArt, {
    bool toastsOnBoard = false,
  }) {
    return BoardView(
      board: controller.board,
      theme: theme,
      fx: fx,
      cursor: shiftMode ? (shiftFrom ?? cursor) : cursor,
      axeMode: trailAxeMode,
      shiftMode: shiftMode,
      shiftTargets: shiftFrom == null || !shiftMode
          ? const <int>{}
          : {
              for (final d in ShiftDirection.values)
                ?MergeCampController.shiftTarget(shiftFrom!, d),
            },
      animateArt: loopingArt,
      nextTier: controller.nextTier,
      previewPlacement: controller.previewPlacement,
      guidedIndex: guidedIndex,
      danger: controller.occupiedCount >= dangerOccupied,
      pulseDanger: loopingArt,
      shakeSerial: shakeSerial,
      onCellTap: onCellTap,
      overlays: [
        if (chainLength >= 2)
          Positioned.fill(
            child: ChainBanner(
              key: ValueKey('chain-$chainSerial'),
              chain: chainLength,
              palette: palette,
              onDone: onChainDone,
            ),
          ),
        if (toastsOnBoard && !(shiftMode && shiftFrom != null))
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: _toastColumn(palette),
          ),
      ],
    );
  }

  /// "New camp discovered!" card. Lives in the side column (wide) or over
  /// the top HUD (narrow), never over the board cells.
  Widget? _discoveryBanner(bool loopingArt) {
    if (discoveryTier <= 0) return null;
    return DiscoveryBanner(
      key: ValueKey('discovery-$discoverySerial'),
      tier: discoveryTier,
      theme: theme,
      animateArt: loopingArt,
      onDone: onDiscoveryDone,
    );
  }

  Widget _toastColumn(CampPalette palette, {bool latestOnly = false}) {
    // Hidden toasts stay mounted with their timers running, so they keep
    // their lifetime and never replay when they show again.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (final toast in toasts)
          Visibility(
            key: ValueKey('toast-${toast.id}'),
            visible: !latestOnly || identical(toast, toasts.last),
            maintainState: true,
            maintainAnimation: true,
            child: CampToast(
              message: toast,
              palette: palette,
              onDone: () => onToastDone(toast),
            ),
          ),
      ],
    );
  }

  String get _hint {
    if (trailAxeMode) return 'Tap a camp tile to clear it. Esc cancels.';
    if (shiftMode) {
      return shiftFrom == null
          ? 'Tap the camp to move. Esc cancels.'
          : 'Tap a glowing cell to move there (a camp there is cleared).';
    }
    if (controller.occupiedCount == MergeCampController.cellCount &&
        controller.canUseShift &&
        !controller.canUseTrailAxe) {
      return 'Camp full. Use Shift to open a plot.';
    }
    if (cursor != null) {
      return 'Arrows/WASD move, Enter place, X axe, C shift, R restart.';
    }
    return 'Connect 3 matching camps to merge them.';
  }

  List<Widget> _menuButtons(
    CampPalette palette,
    double size, {
    bool shrink = false,
  }) => [
    PanelIconButton(
      palette: palette,
      icon: Icons.local_fire_department_rounded,
      tooltip: dailyTooltip,
      onPressed: onOpenDaily,
      size: size,
      shrinkTap: shrink,
      badge: dailyOpen,
    ),
    PanelIconButton(
      palette: palette,
      icon: Icons.collections_bookmark_rounded,
      tooltip: 'Camp album',
      onPressed: onOpenAlbum,
      size: size,
      shrinkTap: shrink,
    ),
    PanelIconButton(
      palette: palette,
      icon: Icons.auto_awesome_rounded,
      tooltip: 'Decorate',
      onPressed: onOpenDecor,
      size: size,
      shrinkTap: shrink,
    ),
    PanelIconButton(
      palette: palette,
      icon: Icons.help_outline_rounded,
      tooltip: 'How to play',
      onPressed: onOpenHelp,
      size: size,
      shrinkTap: shrink,
    ),
    PanelIconButton(
      palette: palette,
      icon: soundMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
      tooltip: soundMuted ? 'Sound off' : 'Sound on',
      onPressed: onToggleSound,
      size: size,
      shrinkTap: shrink,
    ),
    PanelIconButton(
      palette: palette,
      icon: Icons.refresh_rounded,
      tooltip: 'Restart run',
      onPressed: onRestart,
      size: size,
      shrinkTap: shrink,
    ),
  ];

  Widget _axeButton(CampPalette palette, {bool compact = false}) {
    return TrailAxeButton(
      palette: palette,
      charges: controller.trailAxes,
      selected: trailAxeMode,
      compact: compact,
      onPressed: controller.canUseTrailAxe || trailAxeMode
          ? onToggleTrailAxe
          : null,
    );
  }

  Widget _shiftButton(CampPalette palette, {bool compact = false}) {
    return ShiftButton(
      palette: palette,
      charges: controller.shifts,
      selected: shiftMode,
      compact: compact,
      onPressed: controller.canUseShift || shiftMode ? onToggleShift : null,
    );
  }

  Widget _bestLine(CampPalette palette, {double fontSize = 14}) {
    final best = math.max(progress.bestScore, controller.score);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.emoji_events_rounded,
          size: fontSize + 4,
          color: palette.accent,
        ),
        const SizedBox(width: 4),
        Text(
          'Best ${formatScore(best)}',
          key: const ValueKey('hud-best'),
          maxLines: 1,
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  /// Desktop / 16:9 iframe: big centered board with side panels.
  Widget _buildWide(BoxConstraints c, CampPalette palette, bool loopingArt) {
    const pad = 16.0;
    // A little extra room below the board so it never touches the bottom
    // edge (hub page, browser chrome).
    const bottomPad = 28.0;
    // Windows taller than 720 px (fullscreen, big monitors) grow the side
    // panels with the height, up to 1.5x, so they keep their weight next to
    // a large board (feature-large-screen-scale).
    final sideScale = wideSideScaleFor(c.maxHeight);
    // Below 632 px the side panels give up width (down to 144 px at
    // wideMinWidth) so the board keeps its 200 px minimum and 20 px gaps.
    final sideFit = (c.maxWidth - pad * 2 - 200 - 20 * 2) / 2;
    final side = (c.maxWidth * 0.23)
        .clamp(math.min(180.0, sideFit), 300.0 * sideScale)
        .toDouble();
    final columnHeight = c.maxHeight - pad - bottomPad;
    // Sticker lanes around the board. The left and right lanes take the
    // place of the gaps, and only when the board keeps its minimum size.
    final lane = (math.min(c.maxWidth, c.maxHeight) * 0.06).clamp(24.0, 52.0);
    final across = c.maxWidth - side * 2 - pad * 2;
    final showSides = across - 12 - lane * 2 >= 200;
    final gap = showSides ? 6.0 : 20.0;
    final boardSide = math.max(
      200.0,
      math.min(
        columnHeight - lane * 2,
        across - gap * 2 - (showSides ? lane * 2 : 0),
      ),
    );

    final left = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: CampTitle(fontSize: 40)),
        const SizedBox(height: 14),
        CampPanel(
          palette: palette,
          child: CampLevelCard(palette: palette, progress: progress),
        ),
        if (_goalLine(palette) case final goal?) ...[
          const SizedBox(height: 12),
          CampPanel(
            palette: palette,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: goal,
          ),
        ],
        const SizedBox(height: 12),
        MissionsPanel(
          palette: palette,
          missions: missions.active,
          setNumber: missions.setNumber,
        ),
        // Notices area: discovery banner and toasts, fixed height so the
        // column never jumps.
        SizedBox(
          height: 190,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              maxHeight: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_discoveryBanner(loopingArt) case final banner?) ...[
                    const SizedBox(height: 10),
                    banner,
                    // The banner leaves room for one toast: keep the newest
                    // whole instead of clipping it (feature-quality-guideline-polish).
                    _toastColumn(palette, latestOnly: true),
                  ] else
                    _toastColumn(palette),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final right = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampPanel(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              PanelCaption('Score', palette: palette),
              const SizedBox(height: 2),
              ScoreValue(
                score: controller.score,
                palette: palette,
                fontSize: 40,
              ),
              const SizedBox(height: 4),
              _bestLine(palette),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CampPanel(
          palette: palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              PanelCaption('Next', palette: palette),
              const SizedBox(height: 8),
              NextTiles(
                tiers: controller.previewTiers,
                theme: theme,
                size: 76,
                animate: loopingArt,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CampPanel(
          palette: palette,
          padding: const EdgeInsets.all(8),
          highlight: trailAxeMode ? palette.accent : null,
          child: _axeButton(palette),
        ),
        const SizedBox(height: 12),
        CampPanel(
          palette: palette,
          padding: const EdgeInsets.all(8),
          highlight: shiftMode ? palette.accent : null,
          child: _shiftButton(palette),
        ),
        const SizedBox(height: 12),
        CampPanel(
          palette: palette,
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Six buttons: scale the row down instead of overflowing.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 288,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: _menuButtons(palette, 46),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _hint,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    Widget sideColumn(Widget child) => SizedBox(
      width: side,
      height: columnHeight,
      child: FittedBox(
        fit: sideScale > 1 ? BoxFit.contain : BoxFit.scaleDown,
        alignment: Alignment.center,
        // Panels are laid out at least 270 px wide and scaled as a whole:
        // down on small screens, up (to 1.5x) on tall ones.
        child: SizedBox(width: math.max(side / sideScale, 270), child: child),
      ),
    );

    // The frame takes most of the bottom padding as room for the caption
    // under the board; the board itself stays where it was.
    const captionRoom = bottomPad - 4;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        pad,
        pad,
        pad,
        bottomPad - captionRoom,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          sideColumn(left),
          SizedBox(width: gap),
          _StickerFrame(
            slots: progress.stickerSlots,
            board: boardSide,
            lane: lane,
            showSides: showSides,
            below: captionRoom,
            caption: _caption(palette),
            onStickersTap: _stickersTap,
            child: _board(palette, loopingArt),
          ),
          SizedBox(width: gap),
          sideColumn(right),
        ],
      ),
    );
  }

  /// Phone portrait (and anything not wide enough): stacked layout.
  Widget _buildNarrow(BoxConstraints c, CampPalette palette, bool loopingArt) {
    final small = c.maxWidth < 360;
    final buttonSize = small ? 36.0 : 40.0;
    final banner = _discoveryBanner(loopingArt);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Stack(
            children: [
              _narrowColumn(c, palette, loopingArt, small, buttonSize),
              // Over the score/next panels (not the board); never takes input.
              if (banner != null)
                Positioned(
                  top: buttonSize + 14,
                  left: 0,
                  right: 0,
                  child: Center(child: banner),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _narrowColumn(
    BoxConstraints c,
    CampPalette palette,
    bool loopingArt,
    bool small,
    double buttonSize,
  ) {
    return Column(
      children: [
        Row(
          children: [
            const Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: CampTitle(fontSize: 28),
              ),
            ),
            const SizedBox(width: 6),
            for (final button in _menuButtons(
              palette,
              buttonSize,
              shrink: true,
            )) ...[
              const SizedBox(width: 5),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.panel,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x2A000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: button,
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        CampPanel(
          palette: palette,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PanelCaption('Score', palette: palette),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: ScoreValue(
                        score: controller.score,
                        palette: palette,
                        fontSize: 28,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _bestLine(palette, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 6,
                child: CampLevelCard(
                  palette: palette,
                  progress: progress,
                  compact: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: small ? 64 : 74,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: CampPanel(
                  palette: palette,
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PanelCaption('Next', palette: palette),
                        const SizedBox(width: 10),
                        NextTiles(
                          tiers: controller.previewTiers,
                          theme: theme,
                          size: 54,
                          animate: loopingArt,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CampPanel(
                palette: palette,
                padding: const EdgeInsets.all(6),
                highlight: trailAxeMode ? palette.accent : null,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _axeButton(palette, compact: true),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CampPanel(
                palette: palette,
                padding: const EdgeInsets.all(6),
                highlight: shiftMode ? palette.accent : null,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _shiftButton(palette, compact: true),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (context, area) {
              final stripHeight = small ? 58.0 : 66.0;
              // Sticker lanes above and below the board; the side lanes
              // only when the board leaves room for them.
              final wantedLane = (area.maxWidth * 0.1).clamp(24.0, 44.0);
              final boardRoom =
                  area.maxHeight - stripHeight - 10 - wantedLane * 2;
              // The goal line only when the board stays big enough with it;
              // short windows (landscape phones) keep the board instead. The
              // row stays reserved (empty) in guided practice so the board
              // does not jump when practice ends.
              final goal =
                  math.min(area.maxWidth, boardRoom - _narrowGoalHeight) >=
                      _narrowGoalMinBoard
                  ? (_goalLine(palette) ?? const SizedBox.shrink())
                  : null;
              final boardSide = math.max(
                120.0,
                math.min(
                  area.maxWidth,
                  boardRoom - (goal != null ? _narrowGoalHeight : 0),
                ),
              );
              // Short windows: narrower lanes so five stickers fit a row.
              final lane = StickerSlotGeometry.fitLane(boardSide, wantedLane);
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (goal != null) ...[
                    SizedBox(height: _narrowGoalHeight - 6, child: goal),
                    const SizedBox(height: 6),
                  ],
                  _StickerFrame(
                    slots: progress.stickerSlots,
                    board: boardSide,
                    lane: lane,
                    showSides: area.maxWidth - boardSide >= lane * 2,
                    onStickersTap: _stickersTap,
                    child: _board(palette, loopingArt, toastsOnBoard: true),
                  ),
                  const SizedBox(height: 10),
                  // A caption takes the mission strip's place while it is up,
                  // so it gets a full row and the board never moves.
                  SizedBox(
                    height: stripHeight,
                    child: switch (_caption(palette)) {
                      final caption? => Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(width: area.maxWidth, child: caption),
                        ),
                      ),
                      null => MissionStrip(
                        palette: palette,
                        missions: missions.active,
                        setNumber: missions.setNumber,
                      ),
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The board with its sticker lanes: [lane] above and below, and left and
/// right when [showSides]. Stickers are one static layer in the lanes and
/// never cover the board. The lanes say what the stickers are and open the
/// Decorate screen on tap ([onStickersTap]); [caption] sits just below the
/// board, over the bottom lane and the [below] room under it
/// (feature-quality-guideline-polish Q6, Q9).
class _StickerFrame extends StatelessWidget {
  const _StickerFrame({
    required this.slots,
    required this.board,
    required this.lane,
    required this.showSides,
    required this.child,
    this.caption,
    this.onStickersTap,
    this.below = 0,
  });

  final StickerSlots slots;
  final double board;
  final double lane;
  final bool showSides;
  final Widget child;
  final Widget? caption;
  final VoidCallback? onStickersTap;

  /// Extra room under the bottom lane for [caption].
  final double below;

  static const String stickersTooltip =
      'Camp stickers: one for each camp level. Tap to decorate.';

  Widget _laneTap(Rect rect, int index) => Positioned.fromRect(
    rect: rect,
    child: Tooltip(
      message: stickersTooltip,
      // Screen readers hear the lanes once.
      excludeFromSemantics: index > 0,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: ValueKey('sticker-lane-$index'),
          behavior: HitTestBehavior.opaque,
          onTap: onStickersTap,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Never wider than five stickers per row allow (no-op on big boards).
    final lane = StickerSlotGeometry.fitLane(board, this.lane);
    final side = showSides ? lane : 0.0;
    final rect = Rect.fromLTWH(side, lane, board, board);
    return SizedBox(
      width: board + side * 2,
      height: board + lane * 2 + below,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fromRect(rect: rect, child: child),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('board-stickers'),
                  painter: BoardStickerPainter(
                    slots: slots,
                    boardRect: rect,
                    lane: lane,
                    showSides: showSides,
                    devicePixelRatio:
                        MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
                  ),
                ),
              ),
            ),
          ),
          if (onStickersTap != null && !slots.isEmpty) ...[
            _laneTap(Rect.fromLTWH(side, 0, board, lane), 0),
            _laneTap(Rect.fromLTWH(side, lane + board, board, lane), 1),
            if (showSides) ...[
              _laneTap(Rect.fromLTWH(0, lane, side, board), 2),
              _laneTap(Rect.fromLTWH(side + board, lane, side, board), 3),
            ],
          ],
          // Inside the bottom lane, scaled down when the lane is short, so
          // it stays within the frame and every part of it takes taps.
          if (caption case final caption?)
            Positioned(
              left: side,
              width: board,
              top: lane + board + 2,
              height: math.max(lane - 2 + below, 1),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(width: board, child: caption),
              ),
            ),
        ],
      ),
    );
  }
}

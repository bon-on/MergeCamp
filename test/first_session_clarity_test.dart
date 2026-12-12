import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merge_camp/src/art/camp_tile_art.dart';
import 'package:merge_camp/src/audio/sound_mute_store.dart';
import 'package:merge_camp/src/game/how_to_play.dart';
import 'package:merge_camp/src/game/merge_camp_controller.dart';
import 'package:merge_camp/src/game/merge_camp_screen.dart';
import 'package:merge_camp/src/game/ui/hud.dart';
import 'package:merge_camp/src/meta/camp_progress_store.dart';
import 'package:merge_camp/src/meta/missions.dart';
import 'package:merge_camp/src/platform/game_platform.dart';

// Acceptance tests for harness/specs/feature-quality-guideline-polish.md
// Q6-Q9: caption below the board, guided result badge, readable chain
// label, sticker lanes that explain themselves and open Decorate.

class _TutorialStore extends HowToPlayStore {
  _TutorialStore({this.seen = false});
  bool seen;
  @override
  Future<bool> loadSeen() async => seen;
  @override
  Future<void> markSeen() async => seen = true;
}

class _UnmutedStore extends SoundMuteStore {
  const _UnmutedStore();
  @override
  Future<bool> loadMuted() async => false;
  @override
  Future<void> saveMuted(bool muted) async {}
}

class _Screen {
  _Screen(this.controller, this.missions);
  final MergeCampController controller;
  final MissionBoard missions;
}

Future<_Screen> _pump(
  WidgetTester tester, {
  required HowToPlayStore tutorial,
  required CampProgressStore store,
  Size size = const Size(390, 844),
  int seed = 0,
  GamePlatform platform = const NoopGamePlatform(),
}) async {
  for (final channel in const [
    MethodChannel('merge_camp/audio'),
    SystemChannels.platform,
  ]) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
  }
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = MergeCampController(random: Random(seed));
  addTearDown(controller.dispose);
  final missions = MissionBoard(random: Random(seed));
  await tester.pumpWidget(
    MaterialApp(
      // A new key per pump mounts a fresh screen, like reopening the game.
      key: UniqueKey(),
      home: MergeCampScreen(
        controller: controller,
        missions: missions,
        howToPlayStore: tutorial,
        soundMuteStore: const _UnmutedStore(),
        progressStore: store,
        platform: platform,
        animateArt: false,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return _Screen(controller, missions);
}

const _guidedCaption = 'Tap the glowing plot: 3 tents make a Cook Fire!';
final _board = find.byKey(const ValueKey('board-content'));

const _sizes = [
  Size(1280, 720),
  Size(1100, 620),
  Size(390, 844),
  Size(360, 640),
  Size(640, 360),
  Size(320, 568),
  // GamePix Small player.
  Size(620, 349),
  Size(568, 320),
];

void main() {
  // Real glyph widths: the caption scale depends on how the text wraps, and
  // the test font is much wider than the bundled Roboto the game ships.
  setUpAll(() async {
    final loader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
    }
    await loader.load();
  });

  for (final size in _sizes) {
    testWidgets('the practice caption sits below the board at $size', (
      tester,
    ) async {
      // Q6: no plot is covered, and Skip practice still works.
      await _pump(
        tester,
        tutorial: _TutorialStore(),
        store: MemoryCampProgressStore(),
        size: size,
      );
      final caption = find.text(_guidedCaption);
      expect(caption, findsOneWidget);
      final board = tester.getRect(_board);
      expect(tester.getRect(caption).top, greaterThanOrEqualTo(board.bottom));
      final skip = find.byTooltip('Skip practice');
      expect(tester.getRect(skip).top, greaterThanOrEqualTo(board.bottom));
      // Readable and tappable: scaled to at least 80% and a 20 px button.
      final scale =
          tester.getRect(caption).height / tester.getSize(caption).height;
      expect(scale, greaterThanOrEqualTo(0.8));
      final button = find.descendant(
        of: skip,
        matching: find.byType(TextButton),
      );
      expect(tester.getRect(button).height, greaterThanOrEqualTo(20));
      await tester.tap(skip);
      await tester.pump();
      expect(caption, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the guided plot shows the tent and a badge of what it makes', (
    tester,
  ) async {
    // Q7.
    await _pump(
      tester,
      tutorial: _TutorialStore(),
      store: MemoryCampProgressStore(),
      size: const Size(1280, 720),
    );
    final guided = find.byKey(const ValueKey('guided-plot'));
    expect(guided, findsOneWidget);
    final preview = find.byKey(const ValueKey('placement-preview'));
    expect(preview, findsOneWidget);
    final badge = find.byKey(const ValueKey('guided-result'));
    expect(badge, findsOneWidget);
    // The plot shows the tent being placed; the badge shows the Cook Fire.
    int tierIn(Finder of) => tester
        .widget<CampTileArt>(
          find.descendant(of: of, matching: find.byType(CampTileArt)),
        )
        .tier;
    expect(tierIn(preview), 1);
    expect(tierIn(badge), 2);
    // The badge sits inside the guided plot's cell.
    final cell = tester.getRect(
      find.ancestor(of: guided, matching: find.byType(Stack)).first,
    );
    final badgeRect = tester.getRect(badge);
    expect(cell.contains(badgeRect.center), isTrue);
  });

  testWidgets('desktop chain previews read at 14 px or more', (tester) async {
    // Q8.
    final s = await _pump(
      tester,
      tutorial: _TutorialStore(seen: true),
      store: MemoryCampProgressStore(),
      size: const Size(1280, 720),
    );
    final board = List<int?>.filled(16, null);
    board[1] = 1;
    board[2] = 1;
    board[4] = 2;
    board[8] = 2;
    s.controller.debugLoadBoard(board, nextTier: 1, previewTiers: [1, 2, 1]);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    final label = find.descendant(
      of: find.byKey(const ValueKey('merge-preview')),
      matching: find.textContaining('x2'),
    );
    expect(label, findsOneWidget);
    expect(
      tester.widget<Text>(label).style!.fontSize,
      greaterThanOrEqualTo(14),
    );
  });

  testWidgets('sticker lanes explain the stickers and open Decorate', (
    tester,
  ) async {
    // Q9: not during guided practice, then a tap opens Decorate.
    await _pump(
      tester,
      tutorial: _TutorialStore(),
      store: MemoryCampProgressStore(),
      size: const Size(1280, 720),
    );
    final lane = find.byKey(const ValueKey('sticker-lane-0'));
    expect(lane, findsNothing);
    await tester.tap(find.byTooltip('Skip practice'));
    await tester.pump();

    expect(lane, findsOneWidget);
    expect(
      find.byTooltip(
        'Camp stickers: one for each camp level. Tap to decorate.',
      ),
      findsWidgets,
    );
    // Not while a tool is picked: a missed edge tap must keep it.
    final axe = find.byType(TrailAxeButton);
    await tester.tap(axe);
    await tester.pump();
    expect(lane, findsNothing);
    await tester.tap(axe);
    await tester.pump();

    expect(lane, findsOneWidget);
    await tester.tap(lane);
    await tester.pumpAndSettle();
    expect(find.text('Decorate Camp'), findsOneWidget);
  });
}

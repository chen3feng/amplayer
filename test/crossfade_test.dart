import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/models/track.dart';
import 'package:amplayer/skin.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/crossfade.dart';
import 'package:amplayer/utils/playlist_io.dart';
import 'package:amplayer/widgets/main_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false)..playlist.clear();
}

Track _track(String id, String title, {Duration? duration}) => Track(
  id: id,
  title: title,
  artist: 'Artist',
  path: '/music/$id.mp3',
  duration: duration ?? const Duration(minutes: 4),
);

Future<PlayerController> _armedCrossfadeController({
  bool gapless = false,
}) async {
  final c = await _testController();
  c.playlist.addAll([
    _track('a', 'Alpha'),
    _track('b', 'Beta'),
    _track('c', 'Gamma'),
  ]);
  if (c.crossfade == false) c.toggleCrossfade();
  if (gapless != c.gapless) c.toggleGapless();
  await c.playIndex(0);
  c.debugArmPendingNextForTest();
  expect(c.hasPendingGapless, isTrue);
  expect(c.hasPendingCrossfade, isTrue);
  return c;
}

void main() {
  setUp(() => Skin.applyTheme(AppTheme.original));
  tearDown(() => Skin.applyTheme(AppTheme.original));

  group('planCrossfade', () {
    const now = Duration(seconds: 10);
    const fade = Duration(seconds: 3);

    test('starts the fade one duration before the content end', () {
      final s = planCrossfade(
        engineNow: now,
        contentEnd: const Duration(seconds: 20),
        fadeDuration: fade,
      );
      expect(
        s,
        const CrossfadeSchedule(
          nextStartAt: Duration(seconds: 17),
          fadeDuration: fade,
          commitAt: Duration(seconds: 20),
          immediate: false,
        ),
      );
    });

    test('fits a shortened fade when less than the full fade remains', () {
      // 2 s left: start now and fade over the remaining 2 s.
      final s = planCrossfade(
        engineNow: now,
        contentEnd: const Duration(seconds: 12),
        fadeDuration: fade,
      );
      expect(
        s,
        const CrossfadeSchedule(
          nextStartAt: now,
          fadeDuration: Duration(seconds: 2),
          commitAt: Duration(seconds: 12),
          immediate: true,
        ),
      );
    });

    test('declines when the track is too close to its end', () {
      expect(
        planCrossfade(
          engineNow: now,
          contentEnd: const Duration(seconds: 10, milliseconds: 60),
          fadeDuration: fade,
        ),
        isNull,
      );
      expect(
        planCrossfade(
          engineNow: now,
          contentEnd: const Duration(seconds: 10, milliseconds: 61),
          fadeDuration: fade,
        ),
        isNotNull,
      );
      expect(
        planCrossfade(
          engineNow: now,
          contentEnd: const Duration(seconds: 9),
          fadeDuration: fade,
        ),
        isNull,
      );
    });

    test('declines a zero fade duration and honors a custom lead', () {
      expect(
        planCrossfade(
          engineNow: now,
          contentEnd: const Duration(seconds: 20),
          fadeDuration: Duration.zero,
        ),
        isNull,
      );
      expect(
        planCrossfade(
          engineNow: now,
          contentEnd: const Duration(seconds: 10, milliseconds: 400),
          fadeDuration: fade,
          minLead: const Duration(milliseconds: 500),
        ),
        isNull,
      );
    });
  });

  group('Crossfade controller state (bindAudio: false)', () {
    test('defaults, toggles and persists crossfade and duration', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      expect(c.crossfade, isFalse);
      expect(c.crossfadeSeconds, 3);
      expect(c.crossfadeDuration, const Duration(seconds: 3));

      c.toggleCrossfade();
      expect(c.crossfade, isTrue);
      expect(prefs.getBool('crossfade'), isTrue);

      c.setCrossfadeSeconds(5);
      expect(c.crossfadeSeconds, 5);
      expect(c.crossfadeDuration, const Duration(seconds: 5));
      expect(prefs.getInt('crossfadeSeconds'), 5);

      // Out-of-range durations are clamped and persisted clamped.
      c.setCrossfadeSeconds(99);
      expect(c.crossfadeSeconds, 10);
      expect(prefs.getInt('crossfadeSeconds'), 10);
      c.setCrossfadeSeconds(0);
      expect(c.crossfadeSeconds, 1);

      c.setCrossfadeSeconds(4);
      final reopened = PlayerController(prefs, bindAudio: false);
      addTearDown(reopened.dispose);
      expect(reopened.crossfade, isTrue);
      expect(reopened.crossfadeSeconds, 4);
      expect(reopened.crossfadeDuration, const Duration(seconds: 4));
    });

    test('restores a persisted disabled crossfade', () async {
      SharedPreferences.setMockInitialValues({
        'crossfade': false,
        'crossfadeSeconds': 5,
      });
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      expect(c.crossfade, isFalse);
      expect(c.crossfadeSeconds, 5);
    });

    test(
      'crossfade works with gapless off and respects playback flags',
      () async {
        final c = await _testController();
        addTearDown(c.dispose);
        c.playlist.addAll([
          _track('a', 'Alpha'),
          _track('b', 'Beta'),
          _track('c', 'Gamma'),
        ]);
        c.toggleGapless(); // gapless off
        expect(c.gapless, isFalse);
        await c.playIndex(0);
        // Neither mode enabled: no next track is planned.
        expect(c.planGaplessNextIndex(), isNull);

        c.toggleCrossfade();
        expect(c.crossfade, isTrue);
        expect(c.planGaplessNextIndex(), 1);

        // Last track with repeat off: nothing to crossfade into.
        await c.playIndex(2);
        expect(c.planGaplessNextIndex(), isNull);

        // Repeat all wraps around.
        c.cycleRepeat();
        expect(c.planGaplessNextIndex(), 0);

        // Repeat one uses the normal restart path.
        c.cycleRepeat();
        expect(c.planGaplessNextIndex(), isNull);

        // Stop-after-current suppresses crossfading.
        c.cycleRepeat();
        c.cycleRepeat(); // off
        await c.playIndex(0);
        c.toggleStopAfterCurrent();
        expect(c.planGaplessNextIndex(), isNull);
        c.toggleStopAfterCurrent();
        expect(c.planGaplessNextIndex(), 1);

        // Paused and stopped states do not preload.
        await c.pause();
        expect(c.planGaplessNextIndex(), isNull);
        await c.playOrResume();
        expect(c.planGaplessNextIndex(), 1);
        await c.stop();
        expect(c.planGaplessNextIndex(), isNull);
      },
    );

    test('single-track playlists do not crossfade onto themselves', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.playlist.add(_track('only', 'Only'));
      c.toggleGapless();
      c.toggleCrossfade();
      c.cycleRepeat(); // all
      await c.playIndex(0);
      expect(c.planGaplessNextIndex(), isNull);
    });

    test('shuffle picks a different crossfade target', () async {
      final c = await _armedCrossfadeController();
      addTearDown(c.dispose);
      c.toggleShuffle();
      final next = c.planGaplessNextIndex();
      expect(next, isNotNull);
      expect(next, isNot(0));
    });

    test('pending crossfade is cancelled by pause, seek and stop', () async {
      final c = await _armedCrossfadeController();
      addTearDown(c.dispose);
      await c.pause();
      expect(c.hasPendingGapless, isFalse);
      expect(c.hasPendingCrossfade, isFalse);

      final c2 = await _armedCrossfadeController();
      addTearDown(c2.dispose);
      await c2.seek(const Duration(seconds: 5));
      expect(c2.hasPendingGapless, isFalse);
      expect(c2.hasPendingCrossfade, isFalse);

      final c3 = await _armedCrossfadeController();
      addTearDown(c3.dispose);
      await c3.stop();
      expect(c3.hasPendingGapless, isFalse);
      expect(c3.hasPendingCrossfade, isFalse);
      expect(c3.playing, isFalse);
    });

    test(
      'manual next, previous and playIndex cancel pending crossfade',
      () async {
        final c = await _armedCrossfadeController();
        addTearDown(c.dispose);
        await c.next();
        expect(c.hasPendingGapless, isFalse);
        expect(c.currentIndex, 1);

        final c2 = await _armedCrossfadeController();
        addTearDown(c2.dispose);
        await c2.previous();
        expect(c2.hasPendingGapless, isFalse);
        expect(c2.currentIndex, 2);

        final c3 = await _armedCrossfadeController();
        addTearDown(c3.dispose);
        await c3.playIndex(2);
        expect(c3.hasPendingGapless, isFalse);
        expect(c3.currentIndex, 2);
      },
    );

    test(
      'stop-after-current, fadeout stop and toggles cancel crossfade',
      () async {
        final c = await _armedCrossfadeController();
        addTearDown(c.dispose);
        c.toggleStopAfterCurrent();
        expect(c.hasPendingCrossfade, isFalse);

        final c2 = await _armedCrossfadeController();
        addTearDown(c2.dispose);
        await c2.stopWithFade();
        expect(c2.fadingOut, isTrue);
        expect(c2.hasPendingCrossfade, isFalse);
        await c2.stop();

        // Turning crossfade off cancels the pending crossfade; with gapless
        // off too, nothing is re-armed.
        final c3 = await _armedCrossfadeController();
        addTearDown(c3.dispose);
        c3.toggleCrossfade();
        expect(c3.crossfade, isFalse);
        expect(c3.hasPendingCrossfade, isFalse);
        expect(c3.hasPendingGapless, isFalse);

        // Changing the duration re-evaluates (and with no audio bound cancels)
        // the pending crossfade.
        final c4 = await _armedCrossfadeController();
        addTearDown(c4.dispose);
        c4.setCrossfadeSeconds(5);
        expect(c4.hasPendingGapless, isFalse);
        c4.debugArmPendingNextForTest();
        expect(c4.hasPendingCrossfade, isTrue);
      },
    );

    test('playlist edits cancel a pending crossfade', () async {
      Future<void> check(void Function(PlayerController c) edit) async {
        final c = await _armedCrossfadeController();
        addTearDown(c.dispose);
        edit(c);
        expect(c.hasPendingCrossfade, isFalse);
        expect(c.hasPendingGapless, isFalse);
      }

      await check((c) => c.reorder(1, 2));
      await check((c) {
        c.selectOnly(1);
        c.removeSelected();
      });
      await check((c) {
        c.selectOnly(1);
        c.moveSelection(-1);
      });
      await check((c) => c.sortBy('title'));
      await check((c) => c.shufflePlaylist());
      await check((c) => c.reversePlaylist());
      await check((c) => c.clearPlaylist());
      await check(
        (c) => c.addEntries([
          const PlaylistEntry(
            path: '/music/added.mp3',
            title: 'Added',
            duration: Duration(seconds: 30),
          ),
        ]),
      );
    });

    test(
      'completion with crossfade armed falls back to the next track',
      () async {
        final c = await _armedCrossfadeController();
        addTearDown(c.dispose);
        await c.handleTrackCompleteForTest();
        expect(c.currentIndex, 1);
        expect(c.currentTrack!.id, 'b');
        expect(c.playing, isTrue);
        expect(c.hasPendingGapless, isFalse);
        expect(c.hasPendingCrossfade, isFalse);
      },
    );

    test(
      'crossfade disabled keeps the gapless pending path unchanged',
      () async {
        final c = await _testController();
        addTearDown(c.dispose);
        c.playlist.addAll([_track('a', 'Alpha'), _track('b', 'Beta')]);
        await c.playIndex(0);
        c.debugArmPendingNextForTest();
        expect(c.hasPendingGapless, isTrue);
        expect(c.hasPendingCrossfade, isFalse);

        // Toggling crossfade on with gapless on still allows crossfade.
        c.toggleCrossfade();
        c.debugArmPendingNextForTest();
        expect(c.hasPendingCrossfade, isTrue);
      },
    );
  });

  testWidgets('main menu and button expose crossfade state and duration', (
    tester,
  ) async {
    // A tall surface keeps the whole main menu on screen for tapping.
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = await _testController();
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => MainWindow(c: c),
            ),
          ),
        ),
      ),
    );
    expect(find.byTooltip('Crossfade: off (3s)'), findsOneWidget);

    await tester.tap(find.byTooltip('Crossfade: off (3s)'));
    await tester.pump();
    expect(c.crossfade, isTrue);
    expect(find.byTooltip('Crossfade: on (3s)'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('crossfade'), isTrue);

    await tester.tap(find.byTooltip('Main menu').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Crossfade'), findsOneWidget);
    expect(find.text('Crossfade duration: 3s'), findsOneWidget);

    await tester.tap(find.text('Crossfade duration: 3s'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('CROSSFADE DURATION'), findsOneWidget);
    expect(find.text('Crossfade duration: 5s'), findsOneWidget);

    await tester.tap(find.text('Crossfade duration: 5s'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.crossfadeSeconds, 5);
    expect(prefs.getInt('crossfadeSeconds'), 5);
    expect(find.byTooltip('Crossfade: on (5s)'), findsOneWidget);
  });
}

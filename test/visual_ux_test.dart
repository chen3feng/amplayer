import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/models/track.dart';
import 'package:amplayer/skin.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/state/spectrum_data.dart';
import 'package:amplayer/state/track_notification.dart';
import 'package:amplayer/state/visualizer_settings.dart';
import 'package:amplayer/utils/artwork.dart';
import 'package:amplayer/widgets/main_window.dart';
import 'package:amplayer/widgets/marquee_text.dart';
import 'package:amplayer/widgets/track_notifier.dart';
import 'package:amplayer/widgets/visualizer.dart';

Future<PlayerController> _testController([
  Map<String, Object> prefs = const {},
]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  return PlayerController(p, bindAudio: false);
}

Track _track(
  String id,
  String title, {
  String artist = 'Artist',
  String? album,
  String path = '/music/track.mp3',
}) {
  return Track(
    id: id,
    title: title,
    artist: artist,
    path: path,
    album: album,
    duration: const Duration(minutes: 3),
  );
}

double _marqueeDx(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find.descendant(
      of: find.byType(MarqueeText),
      matching: find.byType(Transform),
    ),
  );
  return transform.transform.getTranslation().x;
}

void main() {
  group('Marquee', () {
    test('overflow helper only scrolls when text exceeds the viewport', () {
      expect(marqueeShouldScroll(120, 120), isFalse);
      expect(marqueeShouldScroll(120.4, 120), isFalse);
      expect(marqueeShouldScroll(121, 120), isTrue);
      expect(marqueeShouldScroll(200, 0), isFalse);
      expect(marqueeShouldScroll(200, 120), isTrue);
    });

    test('marqueeOffset pauses, scrolls linearly and rests at the end', () {
      const start = Duration(milliseconds: 900);
      const scroll = Duration(seconds: 4);
      const end = Duration(milliseconds: 1200);
      double offset(double progress) => marqueeOffset(
        textWidth: 200,
        gap: 36,
        startDelay: start,
        scrollDuration: scroll,
        endPause: end,
        progress: progress,
      );
      final total = start + scroll + end;
      expect(offset(0), 0);
      expect(offset(start.inMicroseconds / total.inMicroseconds), 0);
      // Halfway through the scroll.
      final half =
          (start.inMicroseconds + scroll.inMicroseconds / 2) /
          total.inMicroseconds;
      expect(offset(half), closeTo(-118, 1e-6));
      // Past the scroll: holds at the full distance.
      final rest =
          (start.inMicroseconds + scroll.inMicroseconds + 1) /
          total.inMicroseconds;
      expect(offset(rest), -236);
      expect(offset(1), -236);
    });

    testWidgets('short titles render statically without a scroll transform', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: MarqueeText(
                text: 'Short',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Short'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MarqueeText),
          matching: find.byType(Transform),
        ),
        findsNothing,
      );
    });

    testWidgets('long titles scroll smoothly and reset on track change', (
      tester,
    ) async {
      const long = 'A Very Long Track Title That Cannot Possibly Fit';
      Widget build(String resetKey) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 120,
            child: MarqueeText(
              text: long,
              resetKey: resetKey,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ),
      );

      await tester.pumpWidget(build('track-1'));
      expect(_marqueeDx(tester), 0);
      // During the initial pause the text stays put.
      await tester.pump(const Duration(milliseconds: 500));
      expect(_marqueeDx(tester), 0);
      // Once scrolling starts the text moves left smoothly.
      await tester.pump(const Duration(milliseconds: 1500));
      final moved = _marqueeDx(tester);
      expect(moved, lessThan(-10));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_marqueeDx(tester), lessThan(moved));

      // A track change resets the animation to the beginning.
      await tester.pumpWidget(build('track-2'));
      expect(_marqueeDx(tester), 0);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(_marqueeDx(tester), lessThan(-10));
    });

    testWidgets('reduced motion keeps long titles static', (tester) async {
      const long = 'A Very Long Track Title That Cannot Possibly Fit';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: SizedBox(
                width: 120,
                child: MarqueeText(
                  text: long,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(long), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MarqueeText),
          matching: find.byType(Transform),
        ),
        findsNothing,
      );
    });
  });

  group('Track change notifier', () {
    test('suppresses the notice on initial restore', () async {
      final first = _track('1', 'First', path: '/music/first.mp3');
      final second = _track('2', 'Second', path: '/music/second.mp3');
      SharedPreferences.setMockInitialValues({
        'playlist': jsonEncode([first.toJson(), second.toJson()]),
        'currentIndex': 1,
      });
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      expect(c.currentIndex, 1);
      expect(c.playing, isFalse);
      expect(c.trackNotice, isNull);
    });

    test('announces track changes, dedupes and clears on stop', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.playlist.addAll([
        _track(
          'a',
          'Alpha',
          artist: 'One',
          album: 'Album A',
          path: '/music/a.mp3',
        ),
        _track(
          'b',
          'Beta',
          artist: 'Two',
          album: 'Album B',
          path: '/music/b.mp3',
        ),
      ]);

      await c.playIndex(1);
      final first = c.trackNotice;
      expect(first, isNotNull);
      expect(first!.title, 'Alpha');
      expect(first.artist, 'One');
      expect(first.album, 'Album A');

      // Playing the same track again is not a track change.
      await c.playIndex(1);
      expect(c.trackNotice!.sequence, first.sequence);

      await c.playIndex(2);
      expect(c.trackNotice!.title, 'Beta');
      expect(c.trackNotice!.sequence, greaterThan(first.sequence));

      // Stop suppresses and dismisses any notice.
      await c.stop();
      expect(c.trackNotice, isNull);

      // Replaying after a stop announces again.
      await c.playIndex(2);
      expect(c.trackNotice, isNotNull);
      expect(c.trackNotice!.title, 'Beta');

      c.dismissTrackNotice();
      expect(c.trackNotice, isNull);
    });

    test('toggle persists and suppresses notices when disabled', () async {
      final c = await _testController();
      c.playlist.add(_track('a', 'Alpha', path: '/music/a.mp3'));
      expect(c.trackNotifierEnabled, isTrue);

      c.toggleTrackNotifier();
      expect(c.trackNotifierEnabled, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('trackNotifier'), isFalse);

      await c.playIndex(1);
      expect(c.trackNotice, isNull);
      c.dispose();

      final restored = PlayerController(prefs, bindAudio: false);
      addTearDown(restored.dispose);
      expect(restored.trackNotifierEnabled, isFalse);
      restored.playlist.add(_track('b', 'Beta', path: '/music/b.mp3'));
      await restored.playIndex(1);
      expect(restored.trackNotice, isNull);
    });

    testWidgets(
      'overlay shows on track change, ignores input and auto-dismisses',
      (tester) async {
        final c = await _testController();
        addTearDown(c.dispose);
        c.playlist.add(
          _track(
            'b',
            'Second Song',
            artist: 'Second Artist',
            album: 'Second Album',
            path: '/music/second.mp3',
          ),
        );
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(AmplayerApp(controller: c));
        await tester.pump();
        expect(find.byType(TrackNotifierCard), findsNothing);

        await c.playIndex(1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Second Song'), findsWidgets);
        expect(find.text('Second Artist'), findsOneWidget);
        expect(find.text('Second Album'), findsOneWidget);
        expect(
          find.ancestor(
            of: find.byType(TrackNotifierCard),
            matching: find.byWidgetPredicate(
              (w) => w is IgnorePointer && w.ignoring,
            ),
          ),
          findsOneWidget,
        );

        // Auto-dismisses after the display duration (plus fade-out).
        await tester.pump(TrackNotifierOverlay.displayDuration);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(TrackNotifierCard), findsNothing);
      },
    );

    testWidgets('overlay also shows on Android mobile layout', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final c = await _testController();
        addTearDown(c.dispose);
        c.playlist.add(
          _track(
            'b',
            'Mobile Song',
            artist: 'Mobile Artist',
            path: '/music/m.mp3',
          ),
        );
        tester.view.physicalSize = const Size(390 * 3, 844 * 3);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(AmplayerApp(controller: c));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        await c.playIndex(1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(TrackNotifierCard), findsOneWidget);
        expect(find.text('Mobile Song'), findsWidgets);
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('stop dismisses the overlay immediately', (tester) async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.playlist.add(_track('b', 'Second Song', path: '/music/second.mp3'));
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(AmplayerApp(controller: c));
      await c.playIndex(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(TrackNotifierCard), findsOneWidget);

      await c.stop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(TrackNotifierCard), findsNothing);
    });

    testWidgets(
      'overlay loads cover art when available and falls back otherwise',
      (tester) async {
        final png = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        );
        final notice = TrackNotification(
          sequence: 1,
          trackId: 'a',
          title: 'With Art',
          artist: 'Artist',
          album: 'Album',
          path: '/music/a.mp3',
          isAsset: false,
        );
        var dismissed = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TrackNotifierOverlay(
                notice: notice,
                onDismiss: () => dismissed = true,
                artworkLoader: (_) async => png,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.byKey(const ValueKey<String>('track-notifier-artwork')),
          findsOneWidget,
        );

        await tester.pump(TrackNotifierOverlay.displayDuration);
        expect(dismissed, isTrue);
      },
    );

    test(
      'loadTrackArtwork prefers sidecar cover files and tolerates missing art',
      () async {
        final dir = await Directory.systemTemp.createTemp('amplayer_art_');
        addTearDown(() => dir.delete(recursive: true));
        final track = File('${dir.path}/song.mp3');
        await track.writeAsBytes([0, 1, 2, 3]);
        expect(
          await loadTrackArtwork(track.path, allowEmbedded: false),
          isNull,
        );

        final cover = File('${dir.path}/folder.png');
        await cover.writeAsBytes([9, 8, 7]);
        expect(await loadTrackArtwork(track.path, allowEmbedded: false), [
          9,
          8,
          7,
        ]);

        // cover.jpg wins over folder.png regardless of creation order.
        final coverJpg = File('${dir.path}/cover.jpg');
        await coverJpg.writeAsBytes([1, 2, 3, 4]);
        expect(await loadTrackArtwork(track.path, allowEmbedded: false), [
          1,
          2,
          3,
          4,
        ]);

        expect(await loadTrackArtwork('/nonexistent/song.mp3'), isNull);
      },
    );
  });

  group('Visualizer', () {
    test('SpectrumData stores and normalises waveform samples', () {
      final s = SpectrumData(barCount: 28);
      final fft = Float32List(256)..[1] = 1.0;
      final wave = Float32List(8);
      wave[1] = 0.25;
      wave[3] = -0.5;
      wave[7] = 0.5;
      s.updateFromFft(fft, waveform: wave);
      expect(s.live, isTrue);
      expect(s.waveformLive, isTrue);
      expect(s.waveform.length, SpectrumData.defaultWaveformCount);
      expect(s.waveform.every((v) => v >= -1.0 && v <= 1.0), isTrue);
      final peak = s.waveform.reduce((a, b) => a.abs() > b.abs() ? a : b);
      expect(peak.abs(), closeTo(1.0, 1e-4));

      s.reset();
      expect(s.live, isFalse);
      expect(s.waveformLive, isFalse);
      expect(s.waveform.every((v) => v == 0), isTrue);

      // FFT-only updates keep waveformLive false (simulated fallback).
      s.updateFromFft(fft);
      expect(s.live, isTrue);
      expect(s.waveformLive, isFalse);
    });

    test(
      'visualizer mode and style persist across controller reloads',
      () async {
        final c = await _testController();
        expect(c.visualizerMode, VisualizerMode.bars);
        expect(c.visualizerStyle, VisualizerStyle.classic);
        c.setVisualizerMode(VisualizerMode.oscilloscope);
        c.setVisualizerStyle(VisualizerStyle.dots);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('visualizerMode'), 'oscilloscope');
        expect(prefs.getString('visualizerStyle'), 'dots');
        c.dispose();

        final restored = PlayerController(prefs, bindAudio: false);
        addTearDown(restored.dispose);
        expect(restored.visualizerMode, VisualizerMode.oscilloscope);
        expect(restored.visualizerStyle, VisualizerStyle.dots);

        final bad = await _testController({
          'visualizerMode': 'nonsense',
          'visualizerStyle': 'nonsense',
        });
        addTearDown(bad.dispose);
        expect(bad.visualizerMode, VisualizerMode.bars);
        expect(bad.visualizerStyle, VisualizerStyle.classic);
      },
    );

    test('painter repaints only when mode, style, state or data change', () {
      final levels = List<double>.filled(28, 0.5);
      final peaks = List<double>.filled(28, 0.7);
      final wave = List<double>.filled(96, 0.2);
      VisualizerPainter make({
        VisualizerMode mode = VisualizerMode.bars,
        VisualizerStyle style = VisualizerStyle.classic,
        bool playing = true,
        SkinPalette palette = SkinPalette.original,
        List<double>? lv,
        List<double>? pk,
        List<double>? wv,
      }) => VisualizerPainter(
        levels: lv ?? levels,
        peaks: pk ?? peaks,
        waveform: wv ?? wave,
        playing: playing,
        mode: mode,
        style: style,
        palette: palette,
      );

      final base = make();
      expect(base.shouldRepaint(make()), isFalse);
      expect(
        base.shouldRepaint(make(mode: VisualizerMode.oscilloscope)),
        isTrue,
      );
      expect(base.shouldRepaint(make(style: VisualizerStyle.dots)), isTrue);
      expect(base.shouldRepaint(make(playing: false)), isTrue);
      expect(base.shouldRepaint(make(palette: SkinPalette.bento)), isTrue);
      expect(
        base.shouldRepaint(make(lv: List<double>.filled(28, 0.5))),
        isTrue,
      );
      expect(
        base.shouldRepaint(make(pk: List<double>.filled(28, 0.7))),
        isTrue,
      );
      expect(
        base.shouldRepaint(make(wv: List<double>.filled(96, 0.2))),
        isTrue,
      );
    });

    test('painter handles every mode and style without throwing', () {
      final levels = [for (var i = 0; i < 28; i++) i / 28];
      final peaks = [for (var i = 0; i < 28; i++) (i + 4) / 32];
      final wave = [for (var i = 0; i < 96; i++) (i.isEven ? 0.6 : -0.6)];
      for (final mode in VisualizerMode.values) {
        for (final style in VisualizerStyle.values) {
          final painter = VisualizerPainter(
            levels: levels,
            peaks: peaks,
            waveform: wave,
            playing: true,
            mode: mode,
            style: style,
            palette: SkinPalette.modern,
          );
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          expect(
            () => painter.paint(canvas, const Size(236, 58)),
            returnsNormally,
          );
          recorder.endRecording().dispose();
        }
      }
    });

    testWidgets('main menu switches visualizer options and persists them', (
      tester,
    ) async {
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

      bool isChecked(String label) {
        final item = find.ancestor(
          of: find.text(label),
          matching: find.byType(PopupMenuItem<String>),
        );
        expect(item, findsOneWidget);
        return find
            .descendant(of: item, matching: find.text('•'))
            .evaluate()
            .isNotEmpty;
      }

      Future<void> openMenu() async {
        await tester.tap(find.byTooltip('Main menu').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      Future<void> choose(String label) async {
        await openMenu();
        await tester.ensureVisible(find.text(label));
        await tester.pump();
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await openMenu();
      expect(find.text('Visualizer: Bars'), findsOneWidget);
      expect(find.text('Visualizer: Oscilloscope'), findsOneWidget);
      expect(find.text('Visualizer style: Classic'), findsOneWidget);
      expect(find.text('Visualizer style: Dots'), findsOneWidget);
      expect(find.text('Track change notifier'), findsOneWidget);
      expect(isChecked('Visualizer: Bars'), isTrue);
      expect(isChecked('Visualizer style: Classic'), isTrue);
      expect(isChecked('Track change notifier'), isTrue);
      // Dismiss the menu.
      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await choose('Visualizer: Oscilloscope');
      expect(c.visualizerMode, VisualizerMode.oscilloscope);
      final visualizer = tester.widget<SpectrumVisualizer>(
        find.byType(SpectrumVisualizer),
      );
      expect(visualizer.mode, VisualizerMode.oscilloscope);

      await choose('Visualizer style: Dots');
      expect(c.visualizerStyle, VisualizerStyle.dots);
      expect(
        tester
            .widget<SpectrumVisualizer>(find.byType(SpectrumVisualizer))
            .style,
        VisualizerStyle.dots,
      );

      await choose('Track change notifier');
      expect(c.trackNotifierEnabled, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('visualizerMode'), 'oscilloscope');
      expect(prefs.getString('visualizerStyle'), 'dots');
      expect(prefs.getBool('trackNotifier'), isFalse);

      await openMenu();
      expect(isChecked('Visualizer: Bars'), isFalse);
      expect(isChecked('Visualizer: Oscilloscope'), isTrue);
      expect(isChecked('Visualizer style: Classic'), isFalse);
      expect(isChecked('Visualizer style: Dots'), isTrue);
      expect(isChecked('Track change notifier'), isFalse);
    });

    testWidgets('visualizer widget uses the selected painter and animates', (
      tester,
    ) async {
      final c = await _testController();
      addTearDown(c.dispose);
      await c.playIndex(0);
      c.setVisualizerMode(VisualizerMode.oscilloscope);
      c.setVisualizerStyle(VisualizerStyle.dots);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SpectrumVisualizer(
                playing: c.playing,
                spectrum: c.spectrum,
                mode: c.visualizerMode,
                style: c.visualizerStyle,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final customPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(SpectrumVisualizer),
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = customPaint.painter! as VisualizerPainter;
      expect(painter.mode, VisualizerMode.oscilloscope);
      expect(painter.style, VisualizerStyle.dots);
      expect(tester.takeException(), isNull);
    });
  });
}

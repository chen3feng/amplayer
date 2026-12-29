import 'package:amplayer/app.dart';
import 'package:amplayer/services/window_effects.dart';
import 'package:amplayer/services/window_fit.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/widgets/equalizer_window.dart';
import 'package:amplayer/widgets/main_window.dart';
import 'package:amplayer/widgets/playlist_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingFitter extends DesktopWindowFitter {
  _RecordingFitter()
    : super(readBounds: () async => Rect.zero, writeBounds: (_) async {});

  final calls = <(Size, double, bool, bool)>[];
  final zooms = <double>[];
  final shades = <(bool, bool, bool)>[];

  @override
  Future<void> fit({
    required Size contentSize,
    required double stageWidth,
    required bool showEq,
    required bool showPlaylist,
    double zoom = 1.0,
    bool shadeMain = false,
    bool shadeEq = false,
    bool shadePlaylist = false,
  }) async {
    calls.add((contentSize, stageWidth, showEq, showPlaylist));
    zooms.add(zoom);
    shades.add((shadeMain, shadeEq, shadePlaylist));
  }
}

class _RecordingEffects {
  final calls = <bool>[];
  late final effects = DesktopWindowEffects(
    setAlwaysOnTop: (value) async => calls.add(value),
  );
}

Future<PlayerController> _controller([
  Map<String, Object> prefs = const {},
]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  return PlayerController(sp, bindAudio: false);
}

void main() {
  test('normalizeZoom snaps to half steps and clamps to 1x–3x', () {
    expect(normalizeZoom(0.2), 1.0);
    expect(normalizeZoom(1.0), 1.0);
    expect(normalizeZoom(1.3), 1.5);
    expect(normalizeZoom(1.74), 1.5);
    expect(normalizeZoom(2.26), 2.5);
    expect(normalizeZoom(3.0), 3.0);
    expect(normalizeZoom(4.2), 3.0);
    expect(normalizeZoom(double.nan), 1.0);
    expect(zoomedContentWidth(1.0), 440);
    expect(zoomedContentWidth(1.5), 660);
    expect(zoomedContentWidth(2.0), 880);
    expect(zoomedContentWidth(3.0), 1320);
  });

  testWidgets('panel heights match the window fit constants', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      final c = await _controller();
      Future<double> heightOf(Widget w) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: Center(child: w)),
          ),
        );
        await tester.pump();
        return tester.getSize(find.byWidget(w)).height;
      }

      expect(await heightOf(MainWindow(c: c)), kMainPanelHeight);
      expect(
        await heightOf(MainWindow(c: c, shaded: true)),
        kPanelWindowshadeHeight,
      );
      expect(await heightOf(EqualizerWindow(c: c)), kEqualizerPanelHeight);
      expect(
        await heightOf(EqualizerWindow(c: c, shaded: true)),
        kPanelWindowshadeHeight,
      );
      expect(
        await heightOf(PlaylistWindow(c: c, shaded: true)),
        kPanelWindowshadeHeight,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('windowshade collapses panels to their title bars', () {
    expect(kPanelWindowshadeHeight, 44);
    expect(
      fixedStageHeight(showEq: true),
      kMainPanelHeight + kEqualizerPanelHeight,
    );
    expect(
      fixedStageHeight(showEq: true, shadeMain: true),
      44 + kEqualizerPanelHeight,
    );
    expect(fixedStageHeight(showEq: true, shadeMain: true, shadeEq: true), 88);
    expect(
      naturalStageHeight(showEq: true, showPlaylist: true, shadeMain: true),
      44 + kEqualizerPanelHeight + kPlaylistPanelHeight,
    );
    expect(
      naturalStageHeight(
        showEq: false,
        showPlaylist: true,
        shadePlaylist: true,
      ),
      kMainPanelHeight + 44,
    );
    expect(hasFlexiblePlaylist(showPlaylist: true, shadePlaylist: false), true);
    expect(hasFlexiblePlaylist(showPlaylist: true, shadePlaylist: true), false);
    expect(
      hasFlexiblePlaylist(showPlaylist: false, shadePlaylist: false),
      false,
    );

    final limits = computeWindowLimits(
      contentSize: const Size(440, 276.8),
      showEq: false,
      showPlaylist: true,
      shadePlaylist: true,
    );
    expect(limits.aspectRatio, closeTo(550 / (kMainPanelHeight + 44), 1e-9));
    expect(
      limits.minHeight,
      closeTo((kMainPanelHeight + 44) * 320 / 550, 1e-9),
    );
  });

  test(
    'DesktopWindowFitter shades main and restores expanded playlist',
    () async {
      var frame = const Rect.fromLTWH(100, 60, 440, 681.6);
      final writes = <Rect>[];
      final ratios = <double>[];
      final fitter = DesktopWindowFitter(
        readBounds: () async => frame,
        writeBounds: (bounds) async {
          writes.add(bounds);
          frame = bounds;
        },
        writeAspectRatio: (ratio) async => ratios.add(ratio),
      );

      await fitter.fit(
        contentSize: const Size(440, 653.6),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
      );
      expect(writes, isEmpty);

      // User drags the playlist down to 720 px of content height.
      frame = const Rect.fromLTWH(100, 60, 440, 748);
      await fitter.fit(
        contentSize: const Size(440, 720),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
      );
      expect(writes, isEmpty);

      await fitter.fit(
        contentSize: const Size(440, 720),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
        shadeMain: true,
      );
      expect(writes, hasLength(1));
      expect(writes.last.width, 440);
      expect(
        writes.last.height,
        closeTo((44 + kEqualizerPanelHeight + 351) * 0.8 + 28, 0.01),
      );

      // Unshading restores the expanded playlist height (720 px content).
      await fitter.fit(
        contentSize: Size(440, writes.last.height - 28),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
        shadeMain: false,
      );
      expect(writes, hasLength(2));
      expect(writes.last.width, 440);
      expect(writes.last.height, closeTo(720 + 28, 0.01));
      expect(ratios, isEmpty);
    },
  );

  test(
    'DesktopWindowFitter locks aspect when shading without playlist',
    () async {
      var frame = const Rect.fromLTWH(10, 20, 440, 467.2);
      final writes = <Rect>[];
      final ratios = <double>[];
      final fitter = DesktopWindowFitter(
        readBounds: () async => frame,
        writeBounds: (bounds) async {
          writes.add(bounds);
          frame = bounds;
        },
        writeAspectRatio: (ratio) async => ratios.add(ratio),
      );

      await fitter.fit(
        contentSize: const Size(440, 439.2),
        stageWidth: 550,
        showEq: true,
        showPlaylist: false,
      );
      expect(ratios, [550 / fixedStageHeight(showEq: true)]);
      expect(writes, isEmpty);

      await fitter.fit(
        contentSize: const Size(440, 439.2),
        stageWidth: 550,
        showEq: true,
        showPlaylist: false,
        shadeMain: true,
      );
      expect(ratios.last, closeTo(550 / (44 + kEqualizerPanelHeight), 1e-9));
      expect(writes, hasLength(1));
      expect(writes.single.width, 440);
      expect(
        writes.single.height,
        closeTo((44 + kEqualizerPanelHeight) * 0.8 + 28, 0.01),
      );

      await fitter.fit(
        contentSize: Size(440, writes.single.height - 28),
        stageWidth: 550,
        showEq: true,
        showPlaylist: false,
        shadeMain: false,
      );
      expect(ratios.last, closeTo(550 / fixedStageHeight(showEq: true), 1e-9));
      expect(writes, hasLength(2));
      expect(writes.last.height, closeTo(439.2 + 28, 0.01));
    },
  );

  test(
    'DesktopWindowFitter zoom scales the window without letterboxing',
    () async {
      var frame = const Rect.fromLTWH(0, 0, 440, 681.6);
      final writes = <Rect>[];
      final ratios = <double>[];
      final fitter = DesktopWindowFitter(
        readBounds: () async => frame,
        writeBounds: (bounds) async {
          writes.add(bounds);
          frame = bounds;
        },
        writeAspectRatio: (ratio) async => ratios.add(ratio),
      );

      await fitter.fit(
        contentSize: const Size(440, 653.6),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
      );
      expect(writes, isEmpty);

      await fitter.fit(
        contentSize: const Size(440, 653.6),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
        zoom: 2.0,
      );
      expect(writes, hasLength(1));
      expect(writes.single.width, 880);
      expect(writes.single.height, closeTo(817 * 1.6 + 28, 0.01));

      await fitter.fit(
        contentSize: const Size(880, 1307.2),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
        zoom: 1.5,
      );
      expect(writes, hasLength(2));
      expect(writes.last.width, 660);
      expect(writes.last.height, closeTo(817 * 1.2 + 28, 0.01));

      await fitter.fit(
        contentSize: const Size(660, 980.4),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
        zoom: 1.0,
      );
      expect(writes, hasLength(3));
      expect(writes.last.width, 440);
      expect(writes.last.height, closeTo(817 * 0.8 + 28, 0.01));

      // Repeating the same layout and size is a no-op.
      await fitter.fit(
        contentSize: const Size(440, 653.6),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
        zoom: 1.0,
      );
      expect(writes, hasLength(3));
      expect(ratios, isEmpty);
    },
  );

  test('DesktopWindowFitter playlist shade restores expanded height', () async {
    var frame = const Rect.fromLTWH(0, 0, 440, 681.6);
    final writes = <Rect>[];
    final ratios = <double>[];
    final fitter = DesktopWindowFitter(
      readBounds: () async => frame,
      writeBounds: (bounds) async {
        writes.add(bounds);
        frame = bounds;
      },
      writeAspectRatio: (ratio) async => ratios.add(ratio),
    );

    await fitter.fit(
      contentSize: const Size(440, 653.6),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );
    // Expand playlist to 720 px content height.
    frame = const Rect.fromLTWH(0, 0, 440, 748);
    await fitter.fit(
      contentSize: const Size(440, 720),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );
    expect(writes, isEmpty);

    await fitter.fit(
      contentSize: const Size(440, 720),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
      shadePlaylist: true,
    );
    final shadedNatural = fixedStageHeight(showEq: true) + 44;
    expect(ratios.last, closeTo(550 / shadedNatural, 1e-9));
    expect(writes, hasLength(1));
    expect(writes.single.width, 440);
    expect(writes.single.height, closeTo(shadedNatural * 0.8 + 28, 0.01));

    await fitter.fit(
      contentSize: Size(440, writes.single.height - 28),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
      shadePlaylist: false,
    );
    expect(ratios.last, 0);
    expect(writes, hasLength(2));
    expect(writes.last.height, closeTo(720 + 28, 0.01));
  });

  test('window UX settings persist and normalize zoom', () async {
    SharedPreferences.setMockInitialValues({
      'zoom': 1.5,
      'alwaysOnTop': true,
      'shadeMain': true,
      'shadeEq': true,
      'shadePlaylist': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final c = PlayerController(prefs, bindAudio: false);
    expect(c.zoom, 1.5);
    expect(c.alwaysOnTop, isTrue);
    expect(c.shadeMain, isTrue);
    expect(c.shadeEq, isTrue);
    expect(c.shadePlaylist, isTrue);

    c.toggleAlwaysOnTop();
    expect(c.alwaysOnTop, isFalse);
    expect(prefs.getBool('alwaysOnTop'), isFalse);
    c.toggleMainShade();
    c.toggleEqShade();
    c.togglePlaylistShade();
    expect(c.shadeMain, isFalse);
    expect(c.shadeEq, isFalse);
    expect(c.shadePlaylist, isFalse);
    expect(prefs.getBool('shadeMain'), isFalse);
    expect(prefs.getBool('shadeEq'), isFalse);
    expect(prefs.getBool('shadePlaylist'), isFalse);

    c.zoomIn();
    expect(c.zoom, 2.0);
    c.zoomIn();
    expect(c.zoom, 2.5);
    c.zoomIn();
    expect(c.zoom, 3.0);
    c.zoomIn();
    expect(c.zoom, 3.0);
    expect(prefs.getDouble('zoom'), 3.0);
    c.zoomOut();
    expect(c.zoom, 2.5);
    c.resetZoom();
    expect(c.zoom, 1.0);
    c.toggleDoubleSize();
    expect(c.zoom, 2.0);
    c.toggleDoubleSize();
    expect(c.zoom, 1.0);
    expect(prefs.getDouble('zoom'), 1.0);

    // Out-of-range stored zoom is clamped on load.
    SharedPreferences.setMockInitialValues({'zoom': 9.0});
    final prefs2 = await SharedPreferences.getInstance();
    final c2 = PlayerController(prefs2, bindAudio: false);
    expect(c2.zoom, 3.0);
    expect(c2.alwaysOnTop, isFalse);
    expect(c2.shadeMain, isFalse);
    expect(c2.shadeEq, isFalse);
    expect(c2.shadePlaylist, isFalse);
  });

  testWidgets('Zoom shortcuts change zoom and refit the desktop window', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(440, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
    try {
      final c = await _controller();
      final prefs = await SharedPreferences.getInstance();
      final fitter = _RecordingFitter();
      await tester.pumpWidget(AmplayerApp(controller: c, windowFitter: fitter));
      await tester.pump();
      expect(fitter.zooms, [1.0]);

      Future<void> chord(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.pump();
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
      }

      await chord(LogicalKeyboardKey.equal);
      expect(c.zoom, 1.5);
      expect(prefs.getDouble('zoom'), 1.5);
      expect(fitter.zooms.last, 1.5);

      await chord(LogicalKeyboardKey.keyD);
      expect(c.zoom, 2.0);
      expect(fitter.zooms.last, 2.0);

      await chord(LogicalKeyboardKey.equal);
      expect(c.zoom, 2.5);
      await chord(LogicalKeyboardKey.minus);
      expect(c.zoom, 2.0);
      await chord(LogicalKeyboardKey.digit0);
      expect(c.zoom, 1.0);
      expect(fitter.zooms.last, 1.0);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Main menu toggles always on top, windowshade and zoom', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    try {
      final c = await _controller();
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AnimatedBuilder(
                animation: c,
                builder: (_, _) => MainWindow(c: c, shaded: c.shadeMain),
              ),
            ),
          ),
        ),
      );

      Future<void> choose(String label) async {
        await tester.tap(find.byTooltip('Main menu').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.ensureVisible(find.text(label));
        await tester.pump();
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await choose('Always on top');
      expect(c.alwaysOnTop, isTrue);
      expect(prefs.getBool('alwaysOnTop'), isTrue);

      await choose('Double size');
      expect(c.zoom, 2.0);
      expect(prefs.getDouble('zoom'), 2.0);

      await choose('Zoom in');
      expect(c.zoom, 2.5);
      await choose('Zoom out');
      expect(c.zoom, 2.0);
      await choose('Reset zoom');
      expect(c.zoom, 1.0);

      await choose('Windowshade');
      expect(c.shadeMain, isTrue);
      expect(prefs.getBool('shadeMain'), isTrue);
      expect(find.byTooltip('Eject / open files'), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Main title-bar shade button collapses and restores', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(440, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
    try {
      final c = await _controller();
      final fitter = _RecordingFitter();
      await tester.pumpWidget(AmplayerApp(controller: c, windowFitter: fitter));
      await tester.pump();
      expect(find.byTooltip('Eject / open files'), findsOneWidget);

      final shade = find.descendant(
        of: find.byType(MainWindow),
        matching: find.byTooltip('Windowshade'),
      );
      expect(shade, findsOneWidget);
      await tester.tap(shade);
      await tester.pump();
      expect(c.shadeMain, isTrue);
      expect(find.byTooltip('Eject / open files'), findsNothing);
      expect(fitter.shades.last.$1, isTrue);
      expect(
        find.descendant(
          of: find.byType(MainWindow),
          matching: find.byTooltip('Unshade'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(MainWindow),
          matching: find.byTooltip('Unshade'),
        ),
      );
      await tester.pump();
      expect(c.shadeMain, isFalse);
      expect(find.byTooltip('Eject / open files'), findsOneWidget);
      expect(fitter.shades.last.$1, isFalse);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('EQ and playlist title-bar shade buttons collapse panels', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(440, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
    try {
      final c = await _controller();
      final fitter = _RecordingFitter();
      await tester.pumpWidget(AmplayerApp(controller: c, windowFitter: fitter));
      await tester.pump();
      expect(find.text('PRESETS'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(EqualizerWindow),
          matching: find.byTooltip('Windowshade'),
        ),
      );
      await tester.pump();
      expect(c.shadeEq, isTrue);
      expect(find.text('PRESETS'), findsNothing);
      expect(fitter.shades.last.$2, isTrue);

      await tester.tap(
        find.descendant(
          of: find.byType(PlaylistWindow),
          matching: find.byTooltip('Windowshade'),
        ),
      );
      await tester.pump();
      expect(c.shadePlaylist, isTrue);
      expect(find.byType(TextField), findsNothing);
      expect(fitter.shades.last.$3, isTrue);

      await tester.tap(
        find.descendant(
          of: find.byType(PlaylistWindow),
          matching: find.byTooltip('Unshade'),
        ),
      );
      await tester.pump();
      expect(c.shadePlaylist, isFalse);
      expect(find.byType(TextField), findsOneWidget);
      expect(fitter.shades.last.$3, isFalse);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Always on top syncs to desktop window effects', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
    try {
      final c = await _controller();
      final effects = _RecordingEffects();
      await tester.pumpWidget(
        AmplayerApp(controller: c, windowEffects: effects.effects),
      );
      await tester.pump();
      expect(effects.calls, [false]);

      c.toggleAlwaysOnTop();
      await tester.pump();
      await tester.pump();
      expect(effects.calls, [false, true]);

      c.toggleAlwaysOnTop();
      await tester.pump();
      await tester.pump();
      expect(effects.calls, [false, true, false]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Android ignores desktop zoom, windowshade and always on top', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    });
    try {
      final c = await _controller();
      final fitter = _RecordingFitter();
      final effects = _RecordingEffects();
      c.setZoom(2.0);
      c.toggleMainShade();
      await tester.pumpWidget(
        AmplayerApp(
          controller: c,
          windowFitter: fitter,
          windowEffects: effects.effects,
        ),
      );
      await tester.pump();

      expect(fitter.calls, isEmpty);
      expect(effects.calls, isEmpty);
      expect(find.byTooltip('Eject / open files'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MainWindow),
          matching: find.byTooltip('Windowshade'),
        ),
        findsNothing,
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.equal);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(c.zoom, 2.5);
      expect(fitter.calls, isEmpty);

      c.toggleAlwaysOnTop();
      await tester.pump();
      await tester.pump();
      expect(effects.calls, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('F1 help lists zoom shortcuts', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final c = await _controller();
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('KEYBOARD SHORTCUTS'), findsOneWidget);
    expect(find.text('Ctrl/Cmd+='), findsOneWidget);
    expect(find.text('Ctrl/Cmd+-'), findsOneWidget);
    expect(find.text('Ctrl/Cmd+0'), findsOneWidget);
    expect(find.text('Ctrl/Cmd+D'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:amplayer/app.dart';
import 'package:amplayer/services/window_fit.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingFitter extends DesktopWindowFitter {
  _RecordingFitter()
    : super(readBounds: () async => Rect.zero, writeBounds: (_) async {});

  final calls = <(Size, double, double)>[];

  @override
  Future<void> fit({
    required Size contentSize,
    required double stageWidth,
    required double stageHeight,
  }) async {
    calls.add((contentSize, stageWidth, stageHeight));
  }
}

void main() {
  test('DesktopWindowFitter fits height at the current width', () async {
    var frame = const Rect.fromLTWH(100, 60, 440, 690);
    final writes = <Rect>[];
    final fitter = DesktopWindowFitter(
      readBounds: () async => frame,
      writeBounds: (bounds) async {
        writes.add(bounds);
        frame = bounds;
      },
      isMaximized: () async => false,
      isFullScreen: () async => false,
    );

    // 690 - 662 = 28 px of native title bar / chrome.
    await fitter.fit(
      contentSize: const Size(440, 662),
      stageWidth: 550,
      stageHeight: 549,
    );

    expect(writes, hasLength(1));
    final bounds = writes.single;
    expect(bounds.left, 100);
    expect(bounds.top, 60);
    expect(bounds.width, 440);
    expect(bounds.height, closeTo(549 * 440 / 550 + 28, 0.01));
  });

  test(
    'DesktopWindowFitter keeps aspect when the user widens the window',
    () async {
      var frame = const Rect.fromLTWH(100, 60, 440, 690);
      final writes = <Rect>[];
      final fitter = DesktopWindowFitter(
        readBounds: () async => frame,
        writeBounds: (bounds) async {
          writes.add(bounds);
          frame = bounds;
        },
      );

      await fitter.fit(
        contentSize: const Size(440, 662),
        stageWidth: 550,
        stageHeight: 549,
      );
      writes.clear();

      // User drags the right edge wider: width 600, height unchanged.
      frame = const Rect.fromLTWH(100, 60, 600, 467.2);
      await fitter.fit(
        contentSize: const Size(600, 439.2),
        stageWidth: 550,
        stageHeight: 549,
      );

      expect(writes, hasLength(1));
      expect(writes.single.width, 600);
      expect(writes.single.height, closeTo(549 * 600 / 550 + 28, 0.01));
    },
  );

  test('DesktopWindowFitter keeps aspect when the user drags taller', () async {
    var frame = const Rect.fromLTWH(100, 60, 440, 467.2);
    final writes = <Rect>[];
    final fitter = DesktopWindowFitter(
      readBounds: () async => frame,
      writeBounds: (bounds) async {
        writes.add(bounds);
        frame = bounds;
      },
    );

    await fitter.fit(
      contentSize: const Size(440, 439.2),
      stageWidth: 550,
      stageHeight: 549,
    );
    writes.clear();

    // User drags the bottom edge down: height 572, width unchanged.
    frame = const Rect.fromLTWH(100, 60, 440, 600);
    await fitter.fit(
      contentSize: const Size(440, 572),
      stageWidth: 550,
      stageHeight: 549,
    );

    expect(writes, hasLength(1));
    expect(writes.single.width, closeTo(572 * 550 / 549, 0.01));
    expect(writes.single.height, 600);
  });

  test('DesktopWindowFitter locks aspect ratio when panels toggle', () async {
    final ratios = <double>[];
    var frame = const Rect.fromLTWH(0, 0, 440, 690);
    final writes = <Rect>[];
    final fitter = DesktopWindowFitter(
      readBounds: () async => frame,
      writeBounds: (bounds) async {
        writes.add(bounds);
        frame = bounds;
      },
      writeAspectRatio: (ratio) async => ratios.add(ratio),
    );

    await fitter.fit(
      contentSize: const Size(440, 662),
      stageWidth: 550,
      stageHeight: 817,
    );
    expect(ratios, [550 / 817]);
    expect(writes, hasLength(1));

    // Aspect-locked user resize: no aspect update and no extra correction.
    writes.clear();
    frame = Rect.fromLTWH(0, 0, 600, 28 + 600 * 817 / 550);
    await fitter.fit(
      contentSize: Size(600, 600 * 817 / 550),
      stageWidth: 550,
      stageHeight: 817,
    );
    expect(ratios, hasLength(1));
    expect(writes, isEmpty);

    // Hiding a panel changes the stage aspect and refits the height.
    await fitter.fit(
      contentSize: Size(600, 600 * 817 / 550),
      stageWidth: 550,
      stageHeight: 549,
    );
    expect(ratios, [550 / 817, 550 / 549]);
    expect(writes, hasLength(1));
    expect(writes.single.width, 600);
    expect(writes.single.height, closeTo(549 * 600 / 550 + 28, 0.01));
  });

  test('DesktopWindowFitter skips maximized and fullscreen windows', () async {
    final writes = <Rect>[];
    var maximized = true;
    var fullScreen = false;
    final fitter = DesktopWindowFitter(
      readBounds: () async => const Rect.fromLTWH(0, 0, 800, 600),
      writeBounds: (bounds) async => writes.add(bounds),
      isMaximized: () async => maximized,
      isFullScreen: () async => fullScreen,
    );

    await fitter.fit(
      contentSize: const Size(800, 560),
      stageWidth: 550,
      stageHeight: 817,
    );
    maximized = false;
    fullScreen = true;
    await fitter.fit(
      contentSize: const Size(800, 560),
      stageWidth: 550,
      stageHeight: 817,
    );
    expect(writes, isEmpty);

    fullScreen = false;
    await fitter.fit(
      contentSize: const Size(800, 560),
      stageWidth: 550,
      stageHeight: 817,
    );
    expect(writes, hasLength(1));
  });

  test('DesktopWindowFitter skips a resize when already fitted', () async {
    final writes = <Rect>[];
    final fitter = DesktopWindowFitter(
      readBounds: () async => const Rect.fromLTWH(0, 0, 440, 467.2),
      writeBounds: (bounds) async => writes.add(bounds),
    );

    await fitter.fit(
      contentSize: const Size(440, 439.2),
      stageWidth: 550,
      stageHeight: 549,
    );

    expect(writes, isEmpty);
  });

  test('DesktopWindowFitter coalesces rapid requests to the latest', () async {
    final gate = Completer<void>();
    var reads = 0;
    final writes = <Rect>[];
    final fitter = DesktopWindowFitter(
      readBounds: () async {
        reads++;
        if (reads == 1) await gate.future;
        return const Rect.fromLTWH(0, 0, 440, 690);
      },
      writeBounds: (bounds) async => writes.add(bounds),
    );

    final first = fitter.fit(
      contentSize: const Size(440, 662),
      stageWidth: 550,
      stageHeight: 817,
    );
    await Future<void>.delayed(Duration.zero);
    final second = fitter.fit(
      contentSize: const Size(440, 662),
      stageWidth: 550,
      stageHeight: 549,
    );
    gate.complete();
    await Future.wait([first, second]);

    expect(writes, hasLength(2));
    expect(writes.last.height, closeTo(549 * 440 / 550 + 28, 0.01));
  });

  testWidgets('PlayerHome fits the desktop window when panels toggle', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(440, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    try {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      final fitter = _RecordingFitter();

      await tester.pumpWidget(AmplayerApp(controller: c, windowFitter: fitter));
      await tester.pump();

      expect(fitter.calls, hasLength(1));
      expect(fitter.calls.last.$1, const Size(440, 690));
      expect(fitter.calls.last.$2, kStageWidth);
      expect(
        fitter.calls.last.$3,
        naturalStageHeight(showEq: true, showPlaylist: true),
      );

      // Unrelated controller updates must not resize the window again.
      c.setVolume(0.4);
      await tester.pump();
      expect(fitter.calls, hasLength(1));

      // Resizing the window itself must refit it to the new size.
      tester.view.physicalSize = const Size(600, 690);
      await tester.pump();
      expect(fitter.calls, hasLength(2));
      expect(fitter.calls.last.$1, const Size(600, 690));

      c.togglePlaylistWindow();
      await tester.pump();
      expect(fitter.calls, hasLength(3));
      expect(
        fitter.calls.last.$3,
        naturalStageHeight(showEq: true, showPlaylist: false),
      );

      c.toggleEqWindow();
      await tester.pump();
      expect(
        fitter.calls.last.$3,
        naturalStageHeight(showEq: false, showPlaylist: false),
      );

      c.togglePlaylistWindow();
      await tester.pump();
      expect(
        fitter.calls.last.$3,
        naturalStageHeight(showEq: false, showPlaylist: true),
      );
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

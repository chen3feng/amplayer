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

void main() {
  test(
    'DesktopWindowFitter fits height on first layout with playlist',
    () async {
      var frame = const Rect.fromLTWH(100, 60, 440, 690);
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

      // 690 - 662 = 28 px of native title bar / chrome; scale = 440 / 550.
      await fitter.fit(
        contentSize: const Size(440, 662),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
      );

      expect(writes, hasLength(1));
      final bounds = writes.single;
      expect(bounds.left, 100);
      expect(bounds.top, 60);
      expect(bounds.width, 440);
      expect(
        bounds.height,
        closeTo(
          naturalStageHeight(showEq: true, showPlaylist: true) * 0.8 + 28,
          0.01,
        ),
      );
      // Playlist height is flexible, so no aspect ratio is locked.
      expect(ratios, isEmpty);
    },
  );

  test('DesktopWindowFitter only grows the playlist on bottom drag', () async {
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
      showEq: true,
      showPlaylist: true,
    );
    writes.clear();

    // User drags the bottom edge down: width stays 440, height becomes 720.
    frame = const Rect.fromLTWH(100, 60, 440, 748);
    await fitter.fit(
      contentSize: const Size(440, 720),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );

    expect(writes, isEmpty);
  });

  test('DesktopWindowFitter stops shrinking at playlist minimum', () async {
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
      showEq: true,
      showPlaylist: true,
    );
    writes.clear();

    // Dragged up too far: clamp height to main + EQ + minimum playlist.
    frame = const Rect.fromLTWH(100, 60, 440, 528);
    await fitter.fit(
      contentSize: const Size(440, 500),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );

    expect(writes, hasLength(1));
    final minHeight =
        (fixedStageHeight(showEq: true) + kPlaylistMinHeight) * 0.8;
    expect(writes.single.width, 440);
    expect(writes.single.height, closeTo(minHeight + 28, 0.01));
  });

  test(
    'DesktopWindowFitter stops widening when playlist is at minimum',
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
        showEq: true,
        showPlaylist: true,
      );
      writes.clear();

      // Width 560 at the same height would leave the playlist too short.
      frame = const Rect.fromLTWH(100, 60, 560, 681.6);
      await fitter.fit(
        contentSize: const Size(560, 653.6),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
      );

      expect(writes, hasLength(1));
      final minStack = fixedStageHeight(showEq: true) + kPlaylistMinHeight;
      final maxWidth = 653.6 * 550 / minStack;
      expect(writes.single.width, closeTo(maxWidth, 0.01));
      expect(writes.single.height, closeTo(681.6, 0.01));
    },
  );

  test('DesktopWindowFitter locks aspect ratio without playlist', () async {
    var frame = const Rect.fromLTWH(100, 60, 440, 690);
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
      contentSize: const Size(440, 662),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );
    writes.clear();

    await fitter.fit(
      contentSize: const Size(440, 653.6),
      stageWidth: 550,
      showEq: true,
      showPlaylist: false,
    );

    expect(ratios, [550 / fixedStageHeight(showEq: true)]);
    expect(writes, hasLength(1));
    expect(writes.single.width, 440);
    expect(
      writes.single.height,
      closeTo(fixedStageHeight(showEq: true) * 0.8 + 28, 0.01),
    );

    // Reopening the playlist clears the aspect lock and grows the window.
    writes.clear();
    frame = const Rect.fromLTWH(100, 60, 440, 467.2);
    await fitter.fit(
      contentSize: const Size(440, 439.2),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );
    expect(ratios, [550 / fixedStageHeight(showEq: true), 0]);
    expect(writes, hasLength(1));
    expect(
      writes.single.height,
      closeTo(
        naturalStageHeight(showEq: true, showPlaylist: true) * 0.8 + 28,
        0.01,
      ),
    );
  });

  test(
    'DesktopWindowFitter keeps expanded playlist height on EQ toggle',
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
        showEq: true,
        showPlaylist: true,
      );
      // Playlist expanded by dragging the bottom edge to 720 px content height.
      frame = const Rect.fromLTWH(100, 60, 440, 748);
      await fitter.fit(
        contentSize: const Size(440, 720),
        stageWidth: 550,
        showEq: true,
        showPlaylist: true,
      );
      writes.clear();

      await fitter.fit(
        contentSize: const Size(440, 720),
        stageWidth: 550,
        showEq: false,
        showPlaylist: true,
      );

      expect(writes, hasLength(1));
      // Playlist design height stays 351: 720 / 0.8 - 549.
      expect(writes.single.width, 440);
      expect(writes.single.height, closeTo((306 + 351) * 0.8 + 28, 0.01));
    },
  );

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
      showEq: true,
      showPlaylist: true,
    );
    maximized = false;
    fullScreen = true;
    await fitter.fit(
      contentSize: const Size(800, 560),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );
    expect(writes, isEmpty);

    fullScreen = false;
    await fitter.fit(
      contentSize: const Size(800, 560),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
    );
    expect(writes, hasLength(1));
  });

  test('DesktopWindowFitter skips a resize when already fitted', () async {
    final writes = <Rect>[];
    final fitter = DesktopWindowFitter(
      readBounds: () async => const Rect.fromLTWH(0, 0, 440, 681.6),
      writeBounds: (bounds) async => writes.add(bounds),
    );

    await fitter.fit(
      contentSize: const Size(440, 653.6),
      stageWidth: 550,
      showEq: true,
      showPlaylist: true,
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
      showEq: true,
      showPlaylist: true,
    );
    await Future<void>.delayed(Duration.zero);
    final second = fitter.fit(
      contentSize: const Size(440, 662),
      stageWidth: 550,
      showEq: true,
      showPlaylist: false,
    );
    gate.complete();
    await Future.wait([first, second]);

    expect(writes, hasLength(2));
    expect(
      writes.last.height,
      closeTo(fixedStageHeight(showEq: true) * 0.8 + 28, 0.01),
    );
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
      expect(fitter.calls.last.$3, true);
      expect(fitter.calls.last.$4, true);

      // Unrelated controller updates must not resize the window again.
      c.setVolume(0.4);
      await tester.pump();
      expect(fitter.calls, hasLength(1));

      // Resizing the window itself must refresh the fitter's constraints.
      tester.view.physicalSize = const Size(600, 690);
      await tester.pump();
      expect(fitter.calls, hasLength(2));
      expect(fitter.calls.last.$1, const Size(600, 690));

      c.togglePlaylistWindow();
      await tester.pump();
      expect(fitter.calls, hasLength(3));
      expect(fitter.calls.last.$4, false);

      c.toggleEqWindow();
      await tester.pump();
      expect(fitter.calls.last.$3, false);
      expect(fitter.calls.last.$4, false);

      c.togglePlaylistWindow();
      await tester.pump();
      expect(fitter.calls.last.$3, false);
      expect(fitter.calls.last.$4, true);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

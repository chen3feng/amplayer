import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/models/track.dart';
import 'package:amplayer/skin.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/format.dart';
import 'package:amplayer/widgets/digital_display.dart';
import 'package:amplayer/widgets/main_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

Track _track(String id, String title, {Duration? duration}) => Track(
  id: id,
  title: title,
  artist: 'Artist',
  path: '/music/$id.mp3',
  duration: duration ?? const Duration(minutes: 4),
);

void main() {
  setUp(() => Skin.applyTheme(AppTheme.original));
  tearDown(() => Skin.applyTheme(AppTheme.original));

  group('fmtRemaining', () {
    test('formats Winamp-style -MM:SS', () {
      expect(
        fmtRemaining(Duration.zero, const Duration(minutes: 2, seconds: 11)),
        '-02:11',
      );
      expect(
        fmtRemaining(
          const Duration(seconds: 10),
          const Duration(minutes: 2, seconds: 11),
        ),
        '-02:01',
      );
      expect(
        fmtRemaining(
          const Duration(seconds: 65),
          const Duration(minutes: 10),
        ),
        '-08:55',
      );
    });

    test('handles unknown, zero and past-end positions', () {
      expect(fmtRemaining(Duration.zero, Duration.zero), '--:--');
      expect(
        fmtRemaining(Duration.zero, const Duration(seconds: -1)),
        '--:--',
      );
      expect(
        fmtRemaining(
          const Duration(seconds: 20),
          const Duration(seconds: 10),
        ),
        '-00:00',
      );
    });
  });

  group('parseTimeInput', () {
    test('accepts seconds and mm:ss', () {
      expect(parseTimeInput('90'), const Duration(seconds: 90));
      expect(parseTimeInput('0'), Duration.zero);
      expect(parseTimeInput('1:30'), const Duration(seconds: 90));
      expect(parseTimeInput(' 2:05 '), const Duration(seconds: 125));
      expect(parseTimeInput('1:5'), const Duration(seconds: 65));
      expect(parseTimeInput('0:00'), Duration.zero);
    });

    test('rejects invalid input', () {
      expect(parseTimeInput(''), isNull);
      expect(parseTimeInput('   '), isNull);
      expect(parseTimeInput('abc'), isNull);
      expect(parseTimeInput('-5'), isNull);
      expect(parseTimeInput('1:60'), isNull);
      expect(parseTimeInput('1:99'), isNull);
      expect(parseTimeInput('1:2:3'), isNull);
      expect(parseTimeInput(':30'), isNull);
      expect(parseTimeInput('1:'), isNull);
      expect(parseTimeInput('1.5'), isNull);
    });
  });

  test('time display mode toggles, formats and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = PlayerController(prefs, bindAudio: false);
    c.duration = const Duration(minutes: 2, seconds: 11);
    c.position = const Duration(seconds: 10);
    expect(c.timeDisplayText, '0:10');

    c.toggleTimeDisplay();
    expect(c.timeRemaining, isTrue);
    expect(c.timeDisplayText, '-02:01');
    expect(prefs.getBool('timeRemaining'), isTrue);

    final c2 = PlayerController(prefs, bindAudio: false);
    expect(c2.timeRemaining, isTrue);
    c2.toggleTimeDisplay();
    expect(c2.timeRemaining, isFalse);
    expect(prefs.getBool('timeRemaining'), isFalse);
  });

  test('stopAfterCurrent stops at natural end and clears the flag', () async {
    final c = await _testController();
    c.playlist.add(_track('t2', 'Two'));
    await c.playIndex(0);
    c.toggleStopAfterCurrent();
    expect(c.stopAfterCurrent, isTrue);

    await c.handleTrackCompleteForTest();
    expect(c.playing, isFalse);
    expect(c.stopAfterCurrent, isFalse);
    expect(c.currentIndex, 0);
  });

  test('stopAfterCurrent is not bypassed by repeat or shuffle', () async {
    final c = await _testController();
    c.playlist.add(_track('t2', 'Two'));
    await c.playIndex(0);
    c.toggleShuffle();
    c.cycleRepeat(); // all
    c.cycleRepeat(); // one
    expect(c.repeat, LoopMode.one);
    c.toggleStopAfterCurrent();

    await c.handleTrackCompleteForTest();
    expect(c.playing, isFalse);
    expect(c.stopAfterCurrent, isFalse);
    expect(c.currentIndex, 0);
  });

  test('manual next, previous and stop clear stopAfterCurrent', () async {
    final c = await _testController();
    c.playlist.add(_track('t2', 'Two'));
    c.playlist.add(_track('t3', 'Three'));
    await c.playIndex(0);

    c.toggleStopAfterCurrent();
    await c.next();
    expect(c.stopAfterCurrent, isFalse);

    c.toggleStopAfterCurrent();
    await c.previous();
    expect(c.stopAfterCurrent, isFalse);

    c.toggleStopAfterCurrent();
    await c.stop();
    expect(c.stopAfterCurrent, isFalse);
  });

  testWidgets('stopWithFade ramps over 3s and stops without touching volume', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(c.dispose);
    c.setVolume(0.6);
    await c.playIndex(0);

    await c.stopWithFade();
    expect(c.fadingOut, isTrue);
    expect(c.playing, isTrue);
    expect(c.volume, closeTo(0.6, 1e-9));

    await tester.pump(const Duration(seconds: 1));
    expect(c.fadingOut, isTrue);
    expect(c.playing, isTrue);
    expect(c.volume, closeTo(0.6, 1e-9));

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(c.fadingOut, isFalse);
    expect(c.playing, isFalse);
    expect(c.volume, closeTo(0.6, 1e-9));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('volume'), closeTo(0.6, 1e-9));
  });

  testWidgets('pause cancels an in-progress fadeout', (tester) async {
    final c = await _testController();
    addTearDown(c.dispose);
    c.playlist.clear();
    c.playlist.add(_track('long', 'Long'));
    await c.playIndex(0);
    await c.seek(const Duration(seconds: 10));

    await c.stopWithFade();
    await tester.pump(const Duration(seconds: 1));
    expect(c.fadingOut, isTrue);

    await c.pause();
    expect(c.fadingOut, isFalse);
    expect(c.hasSource, isTrue);
    expect(c.position, const Duration(seconds: 10));

    await tester.pump(const Duration(seconds: 4));
    expect(c.playing, isFalse);
    expect(c.hasSource, isTrue);
    expect(c.position, const Duration(seconds: 10));
  });

  testWidgets('stop and track switch cancel an in-progress fadeout', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(c.dispose);
    c.playlist.add(_track('t2', 'Two'));
    await c.playIndex(0);

    await c.stopWithFade();
    await tester.pump(const Duration(seconds: 1));
    await c.stop();
    expect(c.fadingOut, isFalse);
    expect(c.hasSource, isFalse);
    await tester.pump(const Duration(seconds: 4));
    expect(c.playing, isFalse);

    await c.playIndex(0);
    await c.stopWithFade();
    await tester.pump(const Duration(seconds: 1));
    await c.playIndex(1);
    expect(c.fadingOut, isFalse);
    expect(c.playing, isTrue);
    expect(c.currentIndex, 1);
    await tester.pump(const Duration(seconds: 4));
    expect(c.playing, isTrue);
    expect(c.currentIndex, 1);
  });

  testWidgets('playOrResume cancels an in-progress fadeout', (tester) async {
    final c = await _testController();
    addTearDown(c.dispose);
    await c.playIndex(0);
    await c.stopWithFade();
    await tester.pump(const Duration(seconds: 1));
    expect(c.fadingOut, isTrue);

    await c.playOrResume();
    expect(c.fadingOut, isFalse);
    expect(c.playing, isTrue);
    await tester.pump(const Duration(seconds: 4));
    expect(c.playing, isTrue);
  });

  testWidgets('tapping the digital display toggles elapsed / remaining', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      c.dispose();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    c.playlist.clear();
    c.playlist.add(_track('long', 'Long'));
    await c.playIndex(0);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));

    var display = tester.widget<SevenSegmentDisplay>(
      find.byType(SevenSegmentDisplay),
    );
    expect(display.text, '0:00');

    await tester.tap(find.byType(SevenSegmentDisplay));
    await tester.pump();
    expect(c.timeRemaining, isTrue);
    display = tester.widget<SevenSegmentDisplay>(
      find.byType(SevenSegmentDisplay),
    );
    expect(display.text, '-04:00');
  });

  testWidgets('main menu exposes the new time and stop items', (tester) async {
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
    await tester.tap(find.byTooltip('Main menu').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Time remaining'), findsOneWidget);
    expect(find.text('Stop after current'), findsOneWidget);
    expect(find.text('Stop with fadeout'), findsOneWidget);
    expect(find.text('Jump to time...'), findsOneWidget);

    await tester.tap(find.text('Time remaining'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.timeRemaining, isTrue);
  });

  testWidgets('Ctrl+J jump to time dialog validates and seeks', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      c.dispose();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    c.playlist.clear();
    c.playlist.add(_track('long', 'Long'));
    await c.playIndex(0);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));

    Future<void> openDialog() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await openDialog();
    expect(find.text('JUMP TO TIME'), findsOneWidget);
    final field = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );

    await tester.enterText(field, 'abc');
    await tester.tap(find.text('Jump'));
    await tester.pump();
    expect(find.text('Enter seconds or mm:ss'), findsOneWidget);
    expect(c.position, Duration.zero);

    await tester.enterText(field, '10:00');
    await tester.tap(find.text('Jump'));
    await tester.pump();
    expect(find.textContaining('Beyond track length'), findsOneWidget);

    await tester.enterText(field, '1:30');
    await tester.tap(find.text('Jump'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.position, const Duration(seconds: 90));
    expect(find.text('JUMP TO TIME'), findsNothing);
  });

  testWidgets('Ctrl/Cmd+T, Ctrl/Cmd+V, Shift+V and Cmd+Shift+V shortcuts', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      c.dispose();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    c.playlist.add(_track('t2', 'Two'));
    await c.playIndex(0);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.pump();
    expect(c.timeRemaining, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.pump();
    expect(c.timeRemaining, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(c.stopAfterCurrent, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
    await tester.pump();
    expect(c.timeRemaining, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(c.stopAfterCurrent, isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(c.fadingOut, isTrue);
    await c.pause();
    await tester.pump();
    expect(c.fadingOut, isFalse);

    await c.playOrResume();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(c.fadingOut, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await c.pause();
    await tester.pump();
    expect(c.fadingOut, isFalse);
  });
}

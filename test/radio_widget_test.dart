import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/widgets/actions.dart';
import 'package:amplayer/widgets/main_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

void main() {
  testWidgets('Open URL dialog validates and plays a stream', (tester) async {
    final c = await _testController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showOpenUrlDialog(context, c),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('OPEN STREAM URL'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ftp://example.com/live');
    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(
      find.text('Only http:// and https:// stream URLs are supported'),
      findsOneWidget,
    );
    expect(find.text('OPEN STREAM URL'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      'https://example.com/live.mp3',
    );
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.text('OPEN STREAM URL'), findsNothing);
    expect(c.playlist.last.isStream, isTrue);
    expect(c.playlist.last.path, 'https://example.com/live.mp3');
    expect(c.currentIndex, c.playlist.length - 1);
    expect(c.playing, isTrue);
  });

  testWidgets('Ctrl+L opens the stream URL dialog', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('OPEN STREAM URL'), findsOneWidget);
  });

  testWidgets('Main menu has an Open URL entry', (tester) async {
    final c = await _testController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: MainWindow(c: c)),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Main menu').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Open URL...'), findsOneWidget);
  });
}

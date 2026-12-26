import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'services/background_audio.dart';
import 'services/window_title.dart';
import 'state/player_controller.dart';

Future<void> _initWindowTitle(PlayerController controller) async {
  if (!supportsNativeWindowTitle) return;
  try {
    await windowManager.ensureInitialized();
    final sync = WindowTitleSync(controller, setTitle: windowManager.setTitle);
    await sync.applyCurrent();
  } catch (e) {
    debugPrint('Window title init error: $e');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFF0C0E11),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  final prefs = await SharedPreferences.getInstance();
  final controller = PlayerController(prefs);
  await _initWindowTitle(controller);
  if (!kIsWeb && (Platform.isAndroid || Platform.isWindows)) {
    await initBackgroundAudio(controller);
  }
  runApp(AmplayerApp(controller: controller));
}

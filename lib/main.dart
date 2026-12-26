import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'services/background_audio.dart';
import 'services/window_fit.dart';
import 'services/window_title.dart';
import 'state/player_controller.dart';

Future<DesktopWindowFitter?> _initDesktopWindow(
  PlayerController controller,
) async {
  if (!supportsNativeWindowTitle) return null;
  try {
    await windowManager.ensureInitialized();
    // Aspect ratio is locked to the visible panel stack, so maximizing or
    // fullscreening would letterbox the stage; keep the window at its aspect.
    await windowManager.setMaximizable(false);
    final sync = WindowTitleSync(controller, setTitle: windowManager.setTitle);
    await sync.applyCurrent();
    return DesktopWindowFitter(
      readBounds: windowManager.getBounds,
      writeBounds: (bounds) => windowManager.setBounds(bounds),
      writeAspectRatio: windowManager.setAspectRatio,
      isMaximized: windowManager.isMaximized,
      isFullScreen: windowManager.isFullScreen,
    );
  } catch (e) {
    debugPrint('Desktop window init error: $e');
    return null;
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
  final windowFitter = await _initDesktopWindow(controller);
  if (!kIsWeb && (Platform.isAndroid || Platform.isWindows)) {
    await initBackgroundAudio(controller);
  }
  runApp(AmplayerApp(controller: controller, windowFitter: windowFitter));
}

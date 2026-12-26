import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'services/background_audio.dart';
import 'services/desktop_shell.dart';
import 'services/media_keys.dart';
import 'services/window_effects.dart';
import 'services/window_fit.dart';
import 'services/window_title.dart';
import 'skin_loader.dart';
import 'state/player_controller.dart';
import 'widgets/actions.dart' show exitApp;

const MethodChannel _windowChannel = MethodChannel('amplayer/window');

Future<void> _setWindowAspectRatio(double ratio) async {
  if (Platform.isMacOS) {
    // window_manager cannot clear macOS contentAspectRatio, so use the native
    // runner channel which accepts null to remove the constraint.
    await _windowChannel.invokeMethod(
      'setContentAspectRatio',
      ratio > 0 ? ratio : null,
    );
  } else {
    // window_manager clears the constraint for non-positive values.
    await windowManager.setAspectRatio(ratio > 0 ? ratio : -1);
  }
}

class _ResizeEndRefitter with WindowListener {
  _ResizeEndRefitter(this._fitter);

  final DesktopWindowFitter _fitter;

  @override
  void onWindowResized() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitter.refit();
    });
  }
}

Future<DesktopWindowFitter?> _initDesktopWindow(
  PlayerController controller,
) async {
  if (!supportsNativeWindowTitle) return null;
  try {
    await windowManager.ensureInitialized();
    // Maximizing or fullscreening would letterbox the stage; keep the window
    // at its fitted size/aspect instead.
    await windowManager.setMaximizable(false);
    final sync = WindowTitleSync(controller, setTitle: windowManager.setTitle);
    await sync.applyCurrent();
    final fitter = DesktopWindowFitter(
      readBounds: windowManager.getBounds,
      writeBounds: (bounds) => windowManager.setBounds(bounds),
      writeAspectRatio: _setWindowAspectRatio,
      writeMinimumSize: windowManager.setMinimumSize,
      writeMaximumSize: windowManager.setMaximumSize,
      isMaximized: windowManager.isMaximized,
      isFullScreen: windowManager.isFullScreen,
    );
    windowManager.addListener(_ResizeEndRefitter(fitter));
    return fitter;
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
  final bundledSkins = await loadBundledSkins(rootBundle);
  final controller = PlayerController(prefs, bundledSkins: bundledSkins);
  final windowFitter = await _initDesktopWindow(controller);
  final windowEffects = windowFitter == null
      ? null
      : DesktopWindowEffects(setAlwaysOnTop: windowManager.setAlwaysOnTop);
  if (!kIsWeb && (Platform.isAndroid || Platform.isWindows)) {
    await initBackgroundAudio(controller);
  } else {
    // macOS Control Center / media keys and Linux MPRIS.
    await initMediaKeys(controller);
  }
  DesktopShell? desktopShell;
  if (supportsDesktopShell) {
    desktopShell = await initDesktopShell(
      controller,
      onQuit: () async {
        await desktopShell?.dispose();
        exitApp();
      },
    );
  }
  runApp(
    AmplayerApp(
      controller: controller,
      windowFitter: windowFitter,
      windowEffects: windowEffects,
    ),
  );
}

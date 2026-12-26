import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

import '../state/player_controller.dart';
import 'global_hotkeys.dart';
import 'hotkey_manager_platform.dart';
import 'tray_controller.dart';
import 'tray_manager_platform.dart';

/// Whether this build runs on a desktop platform with tray/hotkey support.
bool get supportsDesktopShell =>
    !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

/// [WindowVisibility] backed by `window_manager`.
class WindowManagerVisibility implements WindowVisibility {
  @override
  Future<bool> isVisible() async {
    if (await windowManager.isMinimized()) return false;
    return windowManager.isVisible();
  }

  @override
  Future<void> show() async {
    await windowManager.show();
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.focus();
  }

  @override
  Future<void> hide() => windowManager.hide();
}

/// Owns the desktop tray and global hotkey controllers so they stay alive for
/// the lifetime of the app and can be cleaned up together on quit.
class DesktopShell {
  DesktopShell({required this.tray, required this.hotkeys});

  final TrayController tray;
  final GlobalHotkeyController hotkeys;

  Future<void> dispose() async {
    await hotkeys.dispose();
    await tray.dispose();
  }
}

/// Initializes the system tray and global hotkeys on desktop platforms.
///
/// Returns null on Android/Web or when initialization fails; failures are
/// logged and never prevent the player from starting.
Future<DesktopShell?> initDesktopShell(
  PlayerController controller, {
  required Future<void> Function() onQuit,
}) async {
  if (!supportsDesktopShell) return null;
  try {
    final tray = TrayController(
      controller,
      platform: TrayManagerPlatform(),
      window: WindowManagerVisibility(),
      onQuit: onQuit,
    );
    final hotkeys = GlobalHotkeyController(controller, HotkeyManagerPlatform());
    final shell = DesktopShell(tray: tray, hotkeys: hotkeys);
    await tray.start();
    await hotkeys.start();
    return shell;
  } catch (e) {
    debugPrint('Desktop shell init error: $e');
    return null;
  }
}

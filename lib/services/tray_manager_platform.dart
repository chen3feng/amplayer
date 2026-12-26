import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart';

import 'tray_controller.dart';

/// [TrayPlatform] backed by the `tray_manager` plugin.
class TrayManagerPlatform with TrayListener implements TrayPlatform {
  ValueChanged<TrayAction>? _onAction;
  VoidCallback? _onActivate;
  bool _initialized = false;

  @override
  Future<void> initialize({
    required String iconAsset,
    required String windowsIconAsset,
    required ValueChanged<TrayAction> onAction,
    required VoidCallback onActivate,
  }) async {
    _onAction = onAction;
    _onActivate = onActivate;
    trayManager.addListener(this);
    _initialized = true;
    // tray_manager resolves the path relative to data/flutter_assets on every
    // platform; Windows' LoadImage only understands ICO files.
    final icon = !kIsWeb && Platform.isWindows ? windowsIconAsset : iconAsset;
    await trayManager.setIcon(icon, isTemplate: false, iconSize: 18);
  }

  @override
  Future<void> setMenu(List<TrayMenuItemModel> items) async {
    final menu = Menu(
      items: [
        for (final item in items)
          if (item.isSeparator)
            MenuItem.separator()
          else
            MenuItem(
              key: item.action!.name,
              label: item.label,
              disabled: !item.enabled,
              onClick: (_) => _onAction?.call(item.action!),
            ),
      ],
    );
    await trayManager.setContextMenu(menu);
  }

  @override
  Future<void> setTooltip(String tooltip) async {
    if (!kIsWeb && Platform.isLinux) {
      // Linux appindicator has no tooltip; its label is the closest match.
      await trayManager.setTitle(tooltip);
    } else {
      await trayManager.setToolTip(tooltip);
    }
  }

  @override
  Future<void> destroy() async {
    trayManager.removeListener(this);
    _initialized = false;
    await trayManager.destroy();
  }

  @override
  void onTrayIconMouseDown() {
    if (_initialized) _onActivate?.call();
  }

  @override
  void onTrayIconRightMouseDown() {
    if (!_initialized) return;
    // Linux panels own the menu and open it themselves; macOS and Windows
    // need the plugin to pop it up at the cursor.
    if (!kIsWeb && (Platform.isMacOS || Platform.isWindows)) {
      unawaited(_popUpMenu());
    }
  }

  Future<void> _popUpMenu() async {
    try {
      await trayManager.popUpContextMenu();
    } catch (e) {
      debugPrint('Tray menu popup failed: $e');
    }
  }
}

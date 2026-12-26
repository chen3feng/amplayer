import 'dart:async';

import 'package:flutter/foundation.dart';

import '../state/player_controller.dart';
import '../utils/format.dart';

/// Icon assets for the system tray. The PNG is used on macOS and Linux; the
/// Windows tray API only loads ICO resources.
const String kTrayIconPng = 'assets/tray_icon.png';
const String kTrayIconIco = 'assets/tray_icon.ico';

/// Actions a system tray menu item or click can trigger.
enum TrayAction { toggleWindow, playPause, previous, next, stop, quit }

/// One entry of the tray context menu, independent of the tray plugin so the
/// menu logic can be unit tested without native code.
class TrayMenuItemModel {
  const TrayMenuItemModel.action({
    required TrayAction this.action,
    required this.label,
    this.enabled = true,
  }) : isSeparator = false;

  const TrayMenuItemModel.separator()
    : action = null,
      label = '',
      enabled = false,
      isSeparator = true;

  final TrayAction? action;
  final String label;
  final bool enabled;
  final bool isSeparator;

  @override
  bool operator ==(Object other) =>
      other is TrayMenuItemModel &&
      other.action == action &&
      other.label == label &&
      other.enabled == enabled &&
      other.isSeparator == isSeparator;

  @override
  int get hashCode => Object.hash(action, label, enabled, isSeparator);

  @override
  String toString() =>
      isSeparator ? 'TrayMenuItem.separator' : 'TrayMenuItem($action, $label)';
}

/// The full tray state derived from the player: tooltip text and menu items.
class TraySnapshot {
  const TraySnapshot({required this.tooltip, required this.items});

  final String tooltip;
  final List<TrayMenuItemModel> items;

  @override
  bool operator ==(Object other) =>
      other is TraySnapshot &&
      other.tooltip == tooltip &&
      listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(tooltip, Object.hashAll(items));
}

/// Builds the tray tooltip and menu for the current player state.
TraySnapshot buildTraySnapshot(
  PlayerController c, {
  required bool windowVisible,
}) {
  final track = c.currentTrack;
  final hasPlaylist = c.playlist.isNotEmpty;
  final tooltip = track == null
      ? 'amplayer'
      : 'amplayer — ${track.displayTitle}';
  return TraySnapshot(
    tooltip: tooltip,
    items: [
      TrayMenuItemModel.action(
        action: TrayAction.toggleWindow,
        label: windowVisible ? 'Hide Window' : 'Show Window',
      ),
      const TrayMenuItemModel.separator(),
      TrayMenuItemModel.action(
        action: TrayAction.playPause,
        label: c.playing ? 'Pause' : 'Play',
        enabled: hasPlaylist,
      ),
      TrayMenuItemModel.action(
        action: TrayAction.previous,
        label: 'Previous',
        enabled: hasPlaylist,
      ),
      TrayMenuItemModel.action(
        action: TrayAction.next,
        label: 'Next',
        enabled: hasPlaylist,
      ),
      TrayMenuItemModel.action(
        action: TrayAction.stop,
        label: 'Stop',
        enabled: c.playbackStatus != PlaybackStatus.stopped,
      ),
      const TrayMenuItemModel.separator(),
      const TrayMenuItemModel.action(
        action: TrayAction.quit,
        label: 'Quit amplayer',
      ),
    ],
  );
}

/// Platform tray backend. Implemented by [TrayManagerPlatform] in production
/// and by an in-memory fake in tests.
abstract class TrayPlatform {
  /// Installs the tray icon and starts delivering click/menu callbacks.
  Future<void> initialize({
    required String iconAsset,
    required String windowsIconAsset,
    required ValueChanged<TrayAction> onAction,
    required VoidCallback onActivate,
  });

  /// Replaces the context menu with [items].
  Future<void> setMenu(List<TrayMenuItemModel> items);

  /// Updates the hover tooltip (or status label on Linux).
  Future<void> setTooltip(String tooltip);

  /// Removes the tray icon and unregisters callbacks.
  Future<void> destroy();
}

/// Show/hide backend for the main window. Implemented with window_manager in
/// production and by a fake in tests.
abstract class WindowVisibility {
  Future<bool> isVisible();
  Future<void> show();
  Future<void> hide();
}

/// Keeps the system tray icon, tooltip and menu in sync with the player and
/// dispatches tray actions to the controller and window.
class TrayController {
  TrayController(
    this._controller, {
    required this.platform,
    required this.window,
    required this.onQuit,
    this.iconAsset = kTrayIconPng,
    this.windowsIconAsset = kTrayIconIco,
  });

  final PlayerController _controller;
  final TrayPlatform platform;
  final WindowVisibility window;
  final Future<void> Function() onQuit;
  final String iconAsset;
  final String windowsIconAsset;

  bool _started = false;
  bool _disposed = false;
  bool _quitting = false;
  bool _windowVisible = true;
  TraySnapshot? _lastSnapshot;
  Future<void> _chain = Future<void>.value();

  /// Whether the main window is currently considered visible by the tray.
  bool get windowVisible => _windowVisible;

  /// Applies the tray icon, tooltip and menu and starts syncing with the
  /// controller. Never throws; failures are logged so the app still runs.
  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    _controller.addListener(_onControllerChanged);
    try {
      _windowVisible = await window.isVisible();
    } catch (e) {
      debugPrint('Tray window visibility query failed: $e');
    }
    try {
      await platform.initialize(
        iconAsset: iconAsset,
        windowsIconAsset: windowsIconAsset,
        onAction: _handleAction,
        onActivate: _activate,
      );
    } catch (e) {
      debugPrint('Tray init failed: $e');
      return;
    }
    await sync();
  }

  /// Schedules a sync of tooltip and menu with the current player state.
  Future<void> sync() {
    _chain = _chain.then((_) => _sync());
    return _chain;
  }

  Future<void> _sync() async {
    if (_disposed) return;
    final snapshot = buildTraySnapshot(
      _controller,
      windowVisible: _windowVisible,
    );
    if (snapshot == _lastSnapshot) return;
    final previous = _lastSnapshot;
    _lastSnapshot = snapshot;
    try {
      if (previous == null || previous.tooltip != snapshot.tooltip) {
        await platform.setTooltip(snapshot.tooltip);
      }
      if (previous == null || !listEquals(previous.items, snapshot.items)) {
        await platform.setMenu(snapshot.items);
      }
    } catch (e) {
      // A tray failure (e.g. unsupported desktop environment) must never
      // interrupt playback.
      debugPrint('Tray update failed: $e');
    }
  }

  void _onControllerChanged() {
    if (_disposed) return;
    unawaited(sync());
  }

  /// Left click / double click on the tray icon brings the window back.
  void _activate() {
    if (_disposed) return;
    unawaited(_showWindow());
  }

  Future<void> _showWindow() async {
    try {
      await window.show();
    } catch (e) {
      debugPrint('Tray show window failed: $e');
    }
    if (_disposed) return;
    _windowVisible = true;
    await sync();
  }

  Future<void> _hideWindow() async {
    try {
      await window.hide();
    } catch (e) {
      debugPrint('Tray hide window failed: $e');
    }
    if (_disposed) return;
    _windowVisible = false;
    await sync();
  }

  void _handleAction(TrayAction action) {
    if (_disposed) return;
    unawaited(_runAction(action));
  }

  Future<void> _runAction(TrayAction action) async {
    try {
      switch (action) {
        case TrayAction.toggleWindow:
          if (_windowVisible) {
            await _hideWindow();
          } else {
            await _showWindow();
          }
          break;
        case TrayAction.playPause:
          await _controller.togglePlay();
          break;
        case TrayAction.previous:
          await _controller.previous();
          break;
        case TrayAction.next:
          await _controller.next();
          break;
        case TrayAction.stop:
          await _controller.stop();
          break;
        case TrayAction.quit:
          await _quit();
          break;
      }
    } catch (e) {
      debugPrint('Tray action $action failed: $e');
    }
  }

  Future<void> _quit() async {
    if (_quitting) return;
    _quitting = true;
    await dispose();
    await onQuit();
  }

  /// Stops syncing, removes the tray icon and releases platform resources.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_onControllerChanged);
    if (_started) {
      try {
        await platform.destroy();
      } catch (e) {
        debugPrint('Tray destroy failed: $e');
      }
    }
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../state/player_controller.dart';

/// Transport actions available as system-wide shortcuts.
enum GlobalHotkeyAction {
  playPause,
  previous,
  next,
  volumeUp,
  volumeDown,
  stop,
}

enum GlobalHotkeyModifier { control, alt, shift, meta }

/// A single system-wide shortcut definition, independent of the hotkey plugin
/// so registration logic can be unit tested.
class GlobalHotkeyDefinition {
  const GlobalHotkeyDefinition({
    required this.action,
    required this.label,
    required this.key,
    required this.modifiers,
  });

  final GlobalHotkeyAction action;

  /// Human-readable accelerator shown in menus and help.
  final String label;
  final PhysicalKeyboardKey key;
  final List<GlobalHotkeyModifier> modifiers;
}

/// Default global transport shortcuts. Ctrl+Alt chords are unlikely to clash
/// with single-key player shortcuts and work the same on macOS (Control+Option).
const List<GlobalHotkeyDefinition> defaultGlobalHotkeys = [
  GlobalHotkeyDefinition(
    action: GlobalHotkeyAction.playPause,
    label: 'Ctrl+Alt+Space',
    key: PhysicalKeyboardKey.space,
    modifiers: [GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt],
  ),
  GlobalHotkeyDefinition(
    action: GlobalHotkeyAction.previous,
    label: 'Ctrl+Alt+Left',
    key: PhysicalKeyboardKey.arrowLeft,
    modifiers: [GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt],
  ),
  GlobalHotkeyDefinition(
    action: GlobalHotkeyAction.next,
    label: 'Ctrl+Alt+Right',
    key: PhysicalKeyboardKey.arrowRight,
    modifiers: [GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt],
  ),
  GlobalHotkeyDefinition(
    action: GlobalHotkeyAction.volumeUp,
    label: 'Ctrl+Alt+Up',
    key: PhysicalKeyboardKey.arrowUp,
    modifiers: [GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt],
  ),
  GlobalHotkeyDefinition(
    action: GlobalHotkeyAction.volumeDown,
    label: 'Ctrl+Alt+Down',
    key: PhysicalKeyboardKey.arrowDown,
    modifiers: [GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt],
  ),
  GlobalHotkeyDefinition(
    action: GlobalHotkeyAction.stop,
    label: 'Ctrl+Alt+V',
    key: PhysicalKeyboardKey.keyV,
    modifiers: [GlobalHotkeyModifier.control, GlobalHotkeyModifier.alt],
  ),
];

/// Platform hotkey backend. Implemented by [HotkeyManagerPlatform] in
/// production and by an in-memory fake in tests.
abstract class HotkeyPlatform {
  Future<void> register(
    GlobalHotkeyDefinition definition,
    VoidCallback onPressed,
  );
  Future<void> unregisterAll();
}

/// Registers system-wide transport hotkeys when enabled and unregisters them
/// when the user turns the preference off or the app quits.
///
/// Registration failures (reserved combos, missing desktop portal, missing
/// plugin) are recorded in [failedActions] and never crash the app.
class GlobalHotkeyController {
  GlobalHotkeyController(
    this._controller,
    this._platform, {
    this.bindings = defaultGlobalHotkeys,
  }) {
    _controller.addListener(_onControllerChanged);
  }

  final PlayerController _controller;
  final HotkeyPlatform _platform;
  final List<GlobalHotkeyDefinition> bindings;

  final Set<GlobalHotkeyAction> _failed = {};
  bool? _appliedEnabled;
  bool _disposed = false;
  Future<void> _chain = Future<void>.value();

  /// Bindings that could not be registered the last time they were applied.
  Set<GlobalHotkeyAction> get failedActions => Set.unmodifiable(_failed);

  /// Whether the enabled preference has been applied (even if some or all
  /// registrations failed).
  bool get isApplied => _appliedEnabled ?? false;

  Future<void> start() => sync();

  /// Applies the current preference. Safe to call repeatedly; work is
  /// serialized and skipped when the preference has not changed.
  Future<void> sync() {
    _chain = _chain.then((_) => _sync());
    return _chain;
  }

  Future<void> _sync() async {
    if (_disposed) return;
    final want = _controller.globalHotkeysEnabled;
    if (_appliedEnabled == want) return;
    _appliedEnabled = want;
    if (want) {
      _failed.clear();
      for (final binding in bindings) {
        if (_disposed) break;
        try {
          await _platform.register(binding, () => _handle(binding.action));
        } catch (e) {
          _failed.add(binding.action);
          debugPrint('Global hotkey ${binding.label} failed: $e');
        }
      }
    } else {
      try {
        await _platform.unregisterAll();
      } catch (e) {
        debugPrint('Global hotkey unregister failed: $e');
      }
      _failed.clear();
    }
  }

  void _onControllerChanged() {
    if (_disposed) return;
    if (_controller.globalHotkeysEnabled != _appliedEnabled) {
      unawaited(sync());
    }
  }

  void _handle(GlobalHotkeyAction action) {
    if (_disposed || !_controller.globalHotkeysEnabled) return;
    switch (action) {
      case GlobalHotkeyAction.playPause:
        unawaited(_controller.togglePlay());
        break;
      case GlobalHotkeyAction.previous:
        unawaited(_controller.previous());
        break;
      case GlobalHotkeyAction.next:
        unawaited(_controller.next());
        break;
      case GlobalHotkeyAction.volumeUp:
        _controller.setVolume(_controller.volume + 0.05);
        break;
      case GlobalHotkeyAction.volumeDown:
        _controller.setVolume(_controller.volume - 0.05);
        break;
      case GlobalHotkeyAction.stop:
        unawaited(_controller.stop());
        break;
    }
  }

  /// Unregisters all global shortcuts and stops listening for preference
  /// changes.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_onControllerChanged);
    try {
      await _platform.unregisterAll();
    } catch (e) {
      debugPrint('Global hotkey dispose failed: $e');
    }
    _failed.clear();
    _appliedEnabled = false;
  }
}

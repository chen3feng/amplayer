import 'package:flutter/foundation.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

import 'global_hotkeys.dart';

/// [HotkeyPlatform] backed by the `hotkey_manager` plugin.
class HotkeyManagerPlatform implements HotkeyPlatform {
  @override
  Future<void> register(
    GlobalHotkeyDefinition definition,
    VoidCallback onPressed,
  ) async {
    final hotKey = HotKey(
      key: definition.key,
      modifiers: [for (final m in definition.modifiers) _toModifier(m)],
      scope: HotKeyScope.system,
    );
    await hotKeyManager.register(hotKey, keyDownHandler: (_) => onPressed());
  }

  @override
  Future<void> unregisterAll() => hotKeyManager.unregisterAll();
}

HotKeyModifier _toModifier(GlobalHotkeyModifier modifier) {
  return switch (modifier) {
    GlobalHotkeyModifier.control => HotKeyModifier.control,
    GlobalHotkeyModifier.alt => HotKeyModifier.alt,
    GlobalHotkeyModifier.shift => HotKeyModifier.shift,
    GlobalHotkeyModifier.meta => HotKeyModifier.meta,
  };
}

import 'package:flutter/foundation.dart';

/// Sets whether the desktop window stays above other windows.
typedef WindowBoolSetter = Future<void> Function(bool value);

/// Applies desktop window state that is independent of window fitting, such as
/// always-on-top. Platform failures are logged and retried on the next change.
class DesktopWindowEffects {
  DesktopWindowEffects({required this.setAlwaysOnTop});

  final WindowBoolSetter setAlwaysOnTop;
  bool? _appliedAlwaysOnTop;

  Future<void> syncAlwaysOnTop(bool value) async {
    if (_appliedAlwaysOnTop == value) return;
    _appliedAlwaysOnTop = value;
    try {
      await setAlwaysOnTop(value);
    } catch (e) {
      debugPrint('Window always-on-top failed: $e');
      _appliedAlwaysOnTop = null;
    }
  }
}

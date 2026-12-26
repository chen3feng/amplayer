import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

import '../state/player_controller.dart';
import '../utils/format.dart';

/// Whether this build runs on a desktop platform with a native window title.
bool get supportsNativeWindowTitle =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// Keeps the desktop window title in sync with the current track and playback
/// state.
///
/// [setTitle] is only called when the formatted title actually changes, so
/// position ticks and unrelated UI updates never hit the platform channel.
class WindowTitleSync {
  WindowTitleSync(this._controller, {required this.setTitle}) {
    _controller.addListener(_onControllerChanged);
  }

  final PlayerController _controller;
  final Future<void> Function(String title) setTitle;

  String _lastTitle = '';
  bool _disposed = false;

  /// The title most recently applied (or currently being applied).
  String get title => _lastTitle;

  String _computeTitle() => formatWindowTitle(
    trackTitle: _controller.currentTrack?.displayTitle,
    status: _controller.playbackStatus,
  );

  /// Applies the current title immediately (e.g. at startup).
  Future<void> applyCurrent() {
    final title = _computeTitle();
    if (title == _lastTitle) return Future<void>.value();
    _lastTitle = title;
    return _setTitleSafely(title);
  }

  void _onControllerChanged() {
    if (_disposed) return;
    final title = _computeTitle();
    if (title == _lastTitle) return;
    _lastTitle = title;
    unawaited(_setTitleSafely(title));
  }

  Future<void> _setTitleSafely(String title) async {
    try {
      await setTitle(title);
    } catch (e) {
      // The native window manager may be unavailable (e.g. headless runs);
      // never let a title update break playback or the UI.
      debugPrint('Window title update failed: $e');
    }
  }

  void dispose() {
    _disposed = true;
    _controller.removeListener(_onControllerChanged);
  }
}

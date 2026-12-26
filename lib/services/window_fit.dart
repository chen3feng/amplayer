import 'dart:ui' show Rect, Size;

import 'package:flutter/foundation.dart';

/// Width of the stacked Winamp-style stage at design scale.
const double kStageWidth = 550.0;

/// Natural heights of the three panels at [kStageWidth] with the app fonts.
const double kMainPanelHeight = 306.0;
const double kEqualizerPanelHeight = 243.0;
const double kPlaylistPanelHeight = 268.0;

/// Natural height of the visible panel stack.
double naturalStageHeight({required bool showEq, required bool showPlaylist}) {
  return kMainPanelHeight +
      (showEq ? kEqualizerPanelHeight : 0) +
      (showPlaylist ? kPlaylistPanelHeight : 0);
}

typedef WindowBoundsReader = Future<Rect> Function();
typedef WindowBoundsWriter = Future<void> Function(Rect bounds);
typedef WindowStateReader = Future<bool> Function();

class _FitRequest {
  const _FitRequest({
    required this.contentSize,
    required this.stageWidth,
    required this.stageHeight,
  });

  final Size contentSize;
  final double stageWidth;
  final double stageHeight;
}

/// Resizes the desktop window so the visible panel stack fills it without
/// letterboxing, keeping the current window width, position and native chrome
/// (title bar and borders).
class DesktopWindowFitter {
  DesktopWindowFitter({
    required this.readBounds,
    required this.writeBounds,
    this.isMaximized,
    this.isFullScreen,
  });

  final WindowBoundsReader readBounds;
  final WindowBoundsWriter writeBounds;
  final WindowStateReader? isMaximized;
  final WindowStateReader? isFullScreen;

  _FitRequest? _pending;
  bool _busy = false;

  /// Fits the window height to [stageHeight] at the current content width.
  ///
  /// Requests arriving while a resize is in flight are coalesced so the last
  /// panel state always wins.
  Future<void> fit({
    required Size contentSize,
    required double stageWidth,
    required double stageHeight,
  }) async {
    if (contentSize.width <= 0 || contentSize.height <= 0) return;
    if (stageWidth <= 0 || stageHeight <= 0) return;
    _pending = _FitRequest(
      contentSize: contentSize,
      stageWidth: stageWidth,
      stageHeight: stageHeight,
    );
    if (_busy) return;
    _busy = true;
    try {
      while (_pending != null) {
        final request = _pending!;
        _pending = null;
        await _apply(request);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _apply(_FitRequest request) async {
    try {
      if (await isMaximized?.call() ?? false) return;
      if (await isFullScreen?.call() ?? false) return;
      final frame = await readBounds();
      final chromeWidth = frame.width - request.contentSize.width;
      final chromeHeight = frame.height - request.contentSize.height;
      final targetContentWidth = request.contentSize.width;
      final targetContentHeight =
          request.stageHeight * (targetContentWidth / request.stageWidth);
      final targetFrame = Rect.fromLTWH(
        frame.left,
        frame.top,
        targetContentWidth + chromeWidth,
        targetContentHeight + chromeHeight,
      );
      if ((targetFrame.height - frame.height).abs() < 0.5) return;
      await writeBounds(targetFrame);
    } catch (e) {
      debugPrint('Window fit failed: $e');
    }
  }
}

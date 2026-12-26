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
typedef WindowAspectRatioWriter = Future<void> Function(double aspectRatio);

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
/// letterboxing. Panel toggles keep the current width and fit the height;
/// user resizes adjust the other dimension so the stage aspect ratio is
/// preserved and no side or top/bottom gaps appear.
class DesktopWindowFitter {
  DesktopWindowFitter({
    required this.readBounds,
    required this.writeBounds,
    this.writeAspectRatio,
    this.isMaximized,
    this.isFullScreen,
  });

  final WindowBoundsReader readBounds;
  final WindowBoundsWriter writeBounds;
  final WindowAspectRatioWriter? writeAspectRatio;
  final WindowStateReader? isMaximized;
  final WindowStateReader? isFullScreen;

  _FitRequest? _pending;
  bool _busy = false;
  double? _lastStageHeight;
  Size? _lastTargetContentSize;

  /// Fits the window to [stageHeight] at the current content size.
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

      final previous = _lastTargetContentSize;
      final panelChanged = _lastStageHeight != request.stageHeight;
      if (panelChanged || previous == null) {
        await writeAspectRatio?.call(request.stageWidth / request.stageHeight);
      }
      var fitByWidth = panelChanged || previous == null;
      if (!fitByWidth) {
        final dw =
            (request.contentSize.width - previous.width).abs() / previous.width;
        final dh =
            (request.contentSize.height - previous.height).abs() /
            previous.height;
        // A taller/shorter drag should change the width instead; a wider or
        // narrower drag changes the height.
        fitByWidth = dh <= dw;
      }

      final double targetContentWidth;
      final double targetContentHeight;
      if (fitByWidth) {
        targetContentWidth = request.contentSize.width;
        targetContentHeight =
            request.stageHeight * (targetContentWidth / request.stageWidth);
      } else {
        targetContentHeight = request.contentSize.height;
        targetContentWidth =
            targetContentHeight * (request.stageWidth / request.stageHeight);
      }

      final targetFrame = Rect.fromLTWH(
        frame.left,
        frame.top,
        targetContentWidth + chromeWidth,
        targetContentHeight + chromeHeight,
      );
      _lastStageHeight = request.stageHeight;
      _lastTargetContentSize = Size(targetContentWidth, targetContentHeight);
      final unchanged =
          (targetFrame.width - frame.width).abs() < 0.5 &&
          (targetFrame.height - frame.height).abs() < 0.5;
      if (unchanged) return;
      await writeBounds(targetFrame);
    } catch (e) {
      debugPrint('Window fit failed: $e');
    }
  }
}

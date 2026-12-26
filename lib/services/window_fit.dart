import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

import 'package:flutter/foundation.dart';

/// Width of the stacked Winamp-style stage at design scale.
const double kStageWidth = 550.0;

/// Natural heights of the three panels at [kStageWidth] with the app fonts.
const double kMainPanelHeight = 306.0;
const double kEqualizerPanelHeight = 243.0;
const double kPlaylistPanelHeight = 268.0;

/// Smallest playlist height that still shows the list plus its controls.
const double kPlaylistMinHeight = 148.0;

/// Height of the playlist window chrome with no list rows at all.
const double kPlaylistChromeHeight = kPlaylistPanelHeight - 144.0;

/// Smallest content width the desktop window may shrink to.
const double kMinWindowWidth = 320.0;

/// Sentinel for "no upper bound" passed to window size setters.
const double kUnboundedWindowSize = 100000.0;

/// Natural height of the panels above the playlist (main + optional EQ).
double fixedStageHeight({required bool showEq}) {
  return kMainPanelHeight + (showEq ? kEqualizerPanelHeight : 0);
}

/// Natural height of the visible panel stack.
double naturalStageHeight({required bool showEq, required bool showPlaylist}) {
  return fixedStageHeight(showEq: showEq) +
      (showPlaylist ? kPlaylistPanelHeight : 0);
}

typedef WindowBoundsReader = Future<Rect> Function();
typedef WindowBoundsWriter = Future<void> Function(Rect bounds);
typedef WindowSizeWriter = Future<void> Function(Size size);
typedef WindowStateReader = Future<bool> Function();

/// Aspect ratio writer; 0 clears any previously locked ratio.
typedef WindowAspectRatioWriter = Future<void> Function(double aspectRatio);

/// Allowed content-size range for the desktop window.
class DesktopWindowLimits {
  const DesktopWindowLimits({
    required this.minWidth,
    required this.minHeight,
    required this.maxWidth,
    required this.maxHeight,
    required this.aspectRatio,
  });

  final double minWidth;
  final double minHeight;
  final double maxWidth;
  final double maxHeight;

  /// Content width / height ratio to lock, or 0 when height is free.
  final double aspectRatio;
}

/// Computes the content-size limits for the visible panels.
///
/// Without a playlist the stage has a fixed aspect ratio. With a playlist,
/// the height is free (the playlist absorbs it) while the width is capped so
/// the playlist never shrinks below [kPlaylistMinHeight].
DesktopWindowLimits computeWindowLimits({
  required Size contentSize,
  required bool showEq,
  required bool showPlaylist,
}) {
  final fixed = fixedStageHeight(showEq: showEq);
  if (!showPlaylist) {
    return DesktopWindowLimits(
      minWidth: kMinWindowWidth,
      minHeight: fixed * kMinWindowWidth / kStageWidth,
      maxWidth: kUnboundedWindowSize,
      maxHeight: kUnboundedWindowSize,
      aspectRatio: kStageWidth / fixed,
    );
  }
  final minStack = fixed + kPlaylistMinHeight;
  final minWidth = kMinWindowWidth;
  final minHeight = minStack * contentSize.width / kStageWidth;
  final maxWidth = math.max(
    minWidth,
    contentSize.height * kStageWidth / minStack,
  );
  return DesktopWindowLimits(
    minWidth: minWidth,
    minHeight: minHeight,
    maxWidth: maxWidth,
    maxHeight: kUnboundedWindowSize,
    aspectRatio: 0,
  );
}

class _FitRequest {
  const _FitRequest({
    required this.contentSize,
    required this.stageWidth,
    required this.showEq,
    required this.showPlaylist,
  });

  final Size contentSize;
  final double stageWidth;
  final bool showEq;
  final bool showPlaylist;
}

/// Keeps the desktop window fitted to the visible panel stack.
///
/// Without a playlist the content aspect ratio is locked. With a playlist
/// the height is free so dragging the bottom edge only resizes the playlist,
/// while size limits stop horizontal resizing before black bars can appear.
class DesktopWindowFitter {
  DesktopWindowFitter({
    required this.readBounds,
    required this.writeBounds,
    this.writeAspectRatio,
    this.writeMinimumSize,
    this.writeMaximumSize,
    this.isMaximized,
    this.isFullScreen,
  });

  final WindowBoundsReader readBounds;
  final WindowBoundsWriter writeBounds;
  final WindowAspectRatioWriter? writeAspectRatio;
  final WindowSizeWriter? writeMinimumSize;
  final WindowSizeWriter? writeMaximumSize;
  final WindowStateReader? isMaximized;
  final WindowStateReader? isFullScreen;

  _FitRequest? _pending;
  _FitRequest? _lastRequest;
  bool _busy = false;
  bool? _lastShowEq;
  bool? _lastShowPlaylist;
  double _lastAspectRatio = 0;
  Size? _lastMinFrameSize;
  Size? _lastMaxFrameSize;
  Size? _lastContentSize;

  /// Fits the window to the current panel state and content size.
  ///
  /// Requests arriving while a resize is in flight are coalesced so the last
  /// panel state always wins.
  Future<void> fit({
    required Size contentSize,
    required double stageWidth,
    required bool showEq,
    required bool showPlaylist,
  }) async {
    if (contentSize.width <= 0 || contentSize.height <= 0) return;
    if (stageWidth <= 0) return;
    _pending = _FitRequest(
      contentSize: contentSize,
      stageWidth: stageWidth,
      showEq: showEq,
      showPlaylist: showPlaylist,
    );
    _lastRequest = _pending;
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

  /// Re-applies the most recent fit request, e.g. after a user resize ends.
  Future<void> refit() {
    final request = _lastRequest;
    if (request == null) return Future.value();
    return fit(
      contentSize: request.contentSize,
      stageWidth: request.stageWidth,
      showEq: request.showEq,
      showPlaylist: request.showPlaylist,
    );
  }

  Future<void> _apply(_FitRequest request) async {
    try {
      if (await isMaximized?.call() ?? false) return;
      if (await isFullScreen?.call() ?? false) return;
      final frame = await readBounds();
      final chromeWidth = frame.width - request.contentSize.width;
      final chromeHeight = frame.height - request.contentSize.height;

      final panelChanged =
          _lastShowEq != request.showEq ||
          _lastShowPlaylist != request.showPlaylist;
      if (panelChanged) {
        final scale = request.contentSize.width / request.stageWidth;
        final targetContentHeight = _targetHeightOnPanelChange(request, scale);
        _lastShowEq = request.showEq;
        _lastShowPlaylist = request.showPlaylist;

        final targetContentSize = Size(
          request.contentSize.width,
          targetContentHeight,
        );
        _lastContentSize = targetContentSize;
        final limits = computeWindowLimits(
          contentSize: targetContentSize,
          showEq: request.showEq,
          showPlaylist: request.showPlaylist,
        );
        await _applyLimits(limits, chromeWidth, chromeHeight);
        await _applyAspectRatio(limits.aspectRatio);
        final targetFrame = Rect.fromLTWH(
          frame.left,
          frame.top,
          targetContentSize.width + chromeWidth,
          targetContentSize.height + chromeHeight,
        );
        if (_differs(targetFrame, frame)) await writeBounds(targetFrame);
        return;
      }

      // Same panels: user resized the window. Refresh limits and clamp only
      // when the new size would letterbox the stage or crush the playlist.
      final limits = computeWindowLimits(
        contentSize: request.contentSize,
        showEq: request.showEq,
        showPlaylist: request.showPlaylist,
      );
      await _applyLimits(limits, chromeWidth, chromeHeight);
      await _applyAspectRatio(limits.aspectRatio);

      double targetWidth;
      double targetHeight;
      if (limits.aspectRatio > 0) {
        targetWidth = request.contentSize.width
            .clamp(limits.minWidth, limits.maxWidth)
            .toDouble();
        targetHeight = targetWidth / limits.aspectRatio;
      } else {
        final width = request.contentSize.width;
        final height = request.contentSize.height;
        final minStack =
            fixedStageHeight(showEq: request.showEq) + kPlaylistMinHeight;
        final minHeightAtWidth = minStack * width / request.stageWidth;
        final tooShort = height < minHeightAtWidth;
        final tooWide = width > limits.maxWidth;
        final previous = _lastContentSize;
        var widthDragged = false;
        if (previous != null) {
          final dw = (width - previous.width).abs() / previous.width;
          final dh = (height - previous.height).abs() / previous.height;
          widthDragged = dw > dh;
        }
        if (tooShort && tooWide && widthDragged) {
          // Side edge dragged out past what the playlist can absorb.
          targetWidth = limits.maxWidth;
          targetHeight = height;
        } else if (tooShort) {
          // Bottom edge dragged up past the playlist minimum: grow back at
          // the current width rather than shrinking the window sideways.
          targetWidth = width
              .clamp(limits.minWidth, kUnboundedWindowSize)
              .toDouble();
          targetHeight = minStack * targetWidth / request.stageWidth;
        } else if (tooWide) {
          targetWidth = limits.maxWidth;
          targetHeight = height;
        } else {
          targetWidth = width
              .clamp(limits.minWidth, limits.maxWidth)
              .toDouble();
          targetHeight = math.max(
            height,
            minStack * targetWidth / request.stageWidth,
          );
        }
        _lastContentSize = Size(targetWidth, targetHeight);
      }
      final targetFrame = Rect.fromLTWH(
        frame.left,
        frame.top,
        targetWidth + chromeWidth,
        targetHeight + chromeHeight,
      );
      if (_differs(targetFrame, frame)) await writeBounds(targetFrame);
    } catch (e) {
      debugPrint('Window fit failed: $e');
    }
  }

  double _targetHeightOnPanelChange(_FitRequest request, double scale) {
    if (!request.showPlaylist) {
      return fixedStageHeight(showEq: request.showEq) * scale;
    }
    final newFixed = fixedStageHeight(showEq: request.showEq);
    double playlistDesignHeight;
    if (_lastShowPlaylist == true && _lastShowEq != null) {
      final oldFixed = fixedStageHeight(showEq: _lastShowEq!);
      playlistDesignHeight = request.contentSize.height / scale - oldFixed;
      playlistDesignHeight = math.max(playlistDesignHeight, kPlaylistMinHeight);
    } else {
      playlistDesignHeight = kPlaylistPanelHeight;
    }
    return (newFixed + playlistDesignHeight) * scale;
  }

  Future<void> _applyAspectRatio(double ratio) async {
    if (_lastAspectRatio == ratio) return;
    _lastAspectRatio = ratio;
    await writeAspectRatio?.call(ratio);
  }

  Future<void> _applyLimits(
    DesktopWindowLimits limits,
    double chromeWidth,
    double chromeHeight,
  ) async {
    final minFrame = Size(
      limits.minWidth + chromeWidth,
      limits.minHeight + chromeHeight,
    );
    final maxFrame = Size(
      limits.maxWidth + chromeWidth,
      limits.maxHeight + chromeHeight,
    );
    if (_lastMinFrameSize != minFrame) {
      _lastMinFrameSize = minFrame;
      await writeMinimumSize?.call(minFrame);
    }
    if (_lastMaxFrameSize != maxFrame) {
      _lastMaxFrameSize = maxFrame;
      await writeMaximumSize?.call(maxFrame);
    }
  }

  static bool _differs(Rect a, Rect b) {
    return (a.width - b.width).abs() >= 0.5 ||
        (a.height - b.height).abs() >= 0.5;
  }
}

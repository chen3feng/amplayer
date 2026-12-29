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

/// Height of any panel collapsed to its title bar (32 px bar + 6 px window
/// frame padding per side: 4 px Container padding plus 2 px bevel).
const double kPanelWindowshadeHeight = 44.0;

/// Manual zoom range: 1x–3x in half steps.
const double kZoomMin = 1.0;
const double kZoomMax = 3.0;
const double kZoomStep = 0.5;

/// Content width of the desktop stage at 1x zoom (the compact default window).
const double kZoomBaseWidth = 440.0;

/// Snaps [zoom] to the nearest half step and clamps it to 1x–3x.
double normalizeZoom(double zoom) {
  if (!zoom.isFinite) return kZoomMin;
  final stepped = (zoom / kZoomStep).round() * kZoomStep;
  return stepped.clamp(kZoomMin, kZoomMax).toDouble();
}

/// Content width of the desktop window at [zoom].
double zoomedContentWidth(double zoom) => kZoomBaseWidth * normalizeZoom(zoom);

/// Height of the main panel, optionally collapsed to its title bar.
double mainPanelHeight({required bool shaded}) =>
    shaded ? kPanelWindowshadeHeight : kMainPanelHeight;

/// Height of the equalizer panel, optionally collapsed to its title bar.
double equalizerPanelHeight({required bool shaded}) =>
    shaded ? kPanelWindowshadeHeight : kEqualizerPanelHeight;

/// Height of the playlist panel, optionally collapsed to its title bar.
double playlistPanelHeight({required bool shaded}) =>
    shaded ? kPanelWindowshadeHeight : kPlaylistPanelHeight;

/// Whether the playlist is visible and free to absorb extra window height.
bool hasFlexiblePlaylist({
  required bool showPlaylist,
  required bool shadePlaylist,
}) {
  return showPlaylist && !shadePlaylist;
}

/// Natural height of the panels above the playlist (main + optional EQ).
double fixedStageHeight({
  required bool showEq,
  bool shadeMain = false,
  bool shadeEq = false,
}) {
  return mainPanelHeight(shaded: shadeMain) +
      (showEq ? equalizerPanelHeight(shaded: shadeEq) : 0);
}

/// Natural height of the visible panel stack.
double naturalStageHeight({
  required bool showEq,
  required bool showPlaylist,
  bool shadeMain = false,
  bool shadeEq = false,
  bool shadePlaylist = false,
}) {
  return fixedStageHeight(
        showEq: showEq,
        shadeMain: shadeMain,
        shadeEq: shadeEq,
      ) +
      (showPlaylist ? playlistPanelHeight(shaded: shadePlaylist) : 0);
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
  bool shadeMain = false,
  bool shadeEq = false,
  bool shadePlaylist = false,
}) {
  final fixed = fixedStageHeight(
    showEq: showEq,
    shadeMain: shadeMain,
    shadeEq: shadeEq,
  );
  if (!hasFlexiblePlaylist(
    showPlaylist: showPlaylist,
    shadePlaylist: shadePlaylist,
  )) {
    final natural = naturalStageHeight(
      showEq: showEq,
      showPlaylist: showPlaylist,
      shadeMain: shadeMain,
      shadeEq: shadeEq,
      shadePlaylist: shadePlaylist,
    );
    return DesktopWindowLimits(
      minWidth: kMinWindowWidth,
      minHeight: natural * kMinWindowWidth / kStageWidth,
      maxWidth: kUnboundedWindowSize,
      maxHeight: kUnboundedWindowSize,
      aspectRatio: kStageWidth / natural,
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
    required this.zoom,
    required this.shadeMain,
    required this.shadeEq,
    required this.shadePlaylist,
  });

  final Size contentSize;
  final double stageWidth;
  final bool showEq;
  final bool showPlaylist;
  final double zoom;
  final bool shadeMain;
  final bool shadeEq;
  final bool shadePlaylist;
}

/// Keeps the desktop window fitted to the visible panel stack.
///
/// Without a flexible playlist the content aspect ratio is locked. With a
/// playlist the height is free so dragging the bottom edge only resizes the
/// playlist, while size limits stop horizontal resizing before black bars can
/// appear. Manual zoom scales the fitted window, and windowshade collapses
/// panels to their title bars while preserving the expanded playlist height.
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
  bool? _lastShadeMain;
  bool? _lastShadeEq;
  bool? _lastShadePlaylist;
  double? _lastZoom;
  double _lastAspectRatio = 0;
  Size? _lastMinFrameSize;
  Size? _lastMaxFrameSize;
  Size? _lastContentSize;

  /// Design height of the playlist panel before the current layout change.
  /// Kept across windowshade toggles so unshading restores the expanded size.
  double? _playlistDesignHeight;

  /// Fits the window to the current panel state and content size.
  ///
  /// Requests arriving while a resize is in flight are coalesced so the last
  /// panel state always wins.
  Future<void> fit({
    required Size contentSize,
    required double stageWidth,
    required bool showEq,
    required bool showPlaylist,
    double zoom = 1.0,
    bool shadeMain = false,
    bool shadeEq = false,
    bool shadePlaylist = false,
  }) async {
    if (contentSize.width <= 0 || contentSize.height <= 0) return;
    if (stageWidth <= 0) return;
    _pending = _FitRequest(
      contentSize: contentSize,
      stageWidth: stageWidth,
      showEq: showEq,
      showPlaylist: showPlaylist,
      zoom: normalizeZoom(zoom),
      shadeMain: shadeMain,
      shadeEq: shadeEq,
      shadePlaylist: shadePlaylist,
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
      zoom: request.zoom,
      shadeMain: request.shadeMain,
      shadeEq: request.shadeEq,
      shadePlaylist: request.shadePlaylist,
    );
  }

  Future<void> _apply(_FitRequest request) async {
    try {
      if (await isMaximized?.call() ?? false) return;
      if (await isFullScreen?.call() ?? false) return;
      final frame = await readBounds();
      final chromeWidth = frame.width - request.contentSize.width;
      final chromeHeight = frame.height - request.contentSize.height;

      final layoutChanged =
          _lastShowEq != request.showEq ||
          _lastShowPlaylist != request.showPlaylist ||
          _lastShadeMain != request.shadeMain ||
          _lastShadeEq != request.shadeEq ||
          _lastShadePlaylist != request.shadePlaylist ||
          _lastZoom != request.zoom;
      if (layoutChanged) {
        await _applyLayoutChange(request, frame, chromeWidth, chromeHeight);
        return;
      }

      // Same layout: user resized the window. Refresh limits and clamp only
      // when the new size would letterbox the stage or crush the playlist.
      final limits = computeWindowLimits(
        contentSize: request.contentSize,
        showEq: request.showEq,
        showPlaylist: request.showPlaylist,
        shadeMain: request.shadeMain,
        shadeEq: request.shadeEq,
        shadePlaylist: request.shadePlaylist,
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
            fixedStageHeight(
              showEq: request.showEq,
              shadeMain: request.shadeMain,
              shadeEq: request.shadeEq,
            ) +
            kPlaylistMinHeight;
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
        final fixed = fixedStageHeight(
          showEq: request.showEq,
          shadeMain: request.shadeMain,
          shadeEq: request.shadeEq,
        );
        _playlistDesignHeight = math.max(
          targetHeight / (targetWidth / request.stageWidth) - fixed,
          kPlaylistMinHeight,
        );
      }
      _lastContentSize = Size(targetWidth, targetHeight);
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

  Future<void> _applyLayoutChange(
    _FitRequest request,
    Rect frame,
    double chromeWidth,
    double chromeHeight,
  ) async {
    final oldContent = _lastContentSize ?? request.contentSize;
    final oldScale = oldContent.width / request.stageWidth;
    final zoomChanged = _lastZoom != request.zoom;
    final targetWidth = zoomChanged
        ? zoomedContentWidth(request.zoom)
        : request.contentSize.width;
    final scale = targetWidth / request.stageWidth;
    final flexiblePlaylist = hasFlexiblePlaylist(
      showPlaylist: request.showPlaylist,
      shadePlaylist: request.shadePlaylist,
    );
    final previousFlexible =
        _lastShowPlaylist == true && _lastShadePlaylist == false;

    double playlistDesign;
    if (previousFlexible) {
      final oldFixed = fixedStageHeight(
        showEq: _lastShowEq ?? request.showEq,
        shadeMain: _lastShadeMain ?? request.shadeMain,
        shadeEq: _lastShadeEq ?? request.shadeEq,
      );
      playlistDesign = math.max(
        oldContent.height / oldScale - oldFixed,
        kPlaylistMinHeight,
      );
    } else {
      playlistDesign = _playlistDesignHeight ?? kPlaylistPanelHeight;
    }
    if (flexiblePlaylist || previousFlexible) {
      _playlistDesignHeight = playlistDesign;
    }

    double targetHeight;
    if (flexiblePlaylist) {
      final fixed = fixedStageHeight(
        showEq: request.showEq,
        shadeMain: request.shadeMain,
        shadeEq: request.shadeEq,
      );
      targetHeight = (fixed + playlistDesign) * scale;
    } else {
      targetHeight =
          naturalStageHeight(
            showEq: request.showEq,
            showPlaylist: request.showPlaylist,
            shadeMain: request.shadeMain,
            shadeEq: request.shadeEq,
            shadePlaylist: request.shadePlaylist,
          ) *
          scale;
    }

    _lastShowEq = request.showEq;
    _lastShowPlaylist = request.showPlaylist;
    _lastShadeMain = request.shadeMain;
    _lastShadeEq = request.shadeEq;
    _lastShadePlaylist = request.shadePlaylist;
    _lastZoom = request.zoom;

    final targetContentSize = Size(targetWidth, targetHeight);
    _lastContentSize = targetContentSize;
    final limits = computeWindowLimits(
      contentSize: targetContentSize,
      showEq: request.showEq,
      showPlaylist: request.showPlaylist,
      shadeMain: request.shadeMain,
      shadeEq: request.shadeEq,
      shadePlaylist: request.shadePlaylist,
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

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../skin.dart';
import '../state/track_notification.dart';
import '../utils/artwork.dart';
import 'skin_icons.dart';

/// Transient "now playing" card shown over the player when the track changes.
///
/// The overlay is purely informational: it ignores pointer events, fades in
/// and out, and is styled with the active [Skin] palette so it matches every
/// theme. Cover art is loaded asynchronously from sidecar files or embedded
/// tags and falls back to a skinned placeholder.
class TrackNotifierOverlay extends StatefulWidget {
  final TrackNotification? notice;

  /// Called after [displayDuration] so the owner can dismiss the notice.
  final VoidCallback? onDismiss;

  /// Override for tests; defaults to [loadTrackArtwork].
  final Future<Uint8List?> Function(String path)? artworkLoader;

  /// How long a notice stays visible before auto-dismissing.
  static const Duration displayDuration = Duration(seconds: 4);

  const TrackNotifierOverlay({
    super.key,
    required this.notice,
    this.onDismiss,
    this.artworkLoader,
  });

  @override
  State<TrackNotifierOverlay> createState() => _TrackNotifierOverlayState();
}

class _TrackNotifierOverlayState extends State<TrackNotifierOverlay> {
  Timer? _timer;
  int? _shownSequence;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant TrackNotifierOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  void _syncTimer() {
    final n = widget.notice;
    if (n == null) {
      _timer?.cancel();
      _timer = null;
      _shownSequence = null;
      return;
    }
    if (n.sequence == _shownSequence && _timer != null) return;
    _shownSequence = n.sequence;
    _timer?.cancel();
    _timer = Timer(TrackNotifierOverlay.displayDuration, () {
      _timer = null;
      if (mounted) widget.onDismiss?.call();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.notice;
    return IgnorePointer(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.12),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: n == null
            ? const SizedBox(
                key: ValueKey<String>('track-notifier-none'),
                width: 0,
                height: 0,
              )
            : TrackNotifierCard(
                key: ValueKey<int>(n.sequence),
                notice: n,
                artworkLoader: widget.artworkLoader,
              ),
      ),
    );
  }
}

/// The visual card used by [TrackNotifierOverlay].
class TrackNotifierCard extends StatelessWidget {
  final TrackNotification notice;
  final Future<Uint8List?> Function(String path)? artworkLoader;

  const TrackNotifierCard({
    super.key,
    required this.notice,
    this.artworkLoader,
  });

  @override
  Widget build(BuildContext context) {
    final artist = notice.displayArtist;
    final album = notice.displayAlbum;
    return Semantics(
      liveRegion: true,
      label: 'Now playing: ${notice.title}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            gradient: Skin.screenGradient,
            borderRadius: BorderRadius.circular(Skin.screenRadius),
            border: Border.all(color: Skin.screenBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TrackArtwork(notice: notice, artworkLoader: artworkLoader),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NOW PLAYING',
                      style: TextStyle(
                        fontFamily: 'BarlowSemiCondensed',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                        color: Skin.teal,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notice.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkinText.white(16.5).copyWith(letterSpacing: 0.1),
                    ),
                    if (artist.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'BarlowSemiCondensed',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Skin.textLight,
                          height: 1.0,
                        ),
                      ),
                    ],
                    if (album.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        album,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'BarlowSemiCondensed',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                          color: Skin.textDim,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cover art for a track notice, or a skinned placeholder when none exists.
class TrackArtwork extends StatefulWidget {
  final TrackNotification notice;
  final Future<Uint8List?> Function(String path)? artworkLoader;

  const TrackArtwork({super.key, required this.notice, this.artworkLoader});

  @override
  State<TrackArtwork> createState() => _TrackArtworkState();
}

class _TrackArtworkState extends State<TrackArtwork> {
  Uint8List? _bytes;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TrackArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notice.sequence != widget.notice.sequence ||
        oldWidget.notice.path != widget.notice.path) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    final notice = widget.notice;
    if (notice.isAsset || notice.path.isEmpty) return;
    final loader = widget.artworkLoader ?? loadTrackArtwork;
    Uint8List? bytes;
    try {
      bytes = await loader(notice.path);
    } catch (_) {
      bytes = null;
    }
    if (!mounted || request != _request) return;
    if (bytes != null && bytes.isNotEmpty) {
      setState(() => _bytes = bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final radius = BorderRadius.circular(math.max(3.0, Skin.insetRadius));
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: Skin.insetBorder),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: Skin.spectrumColors,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(
              bytes,
              key: const ValueKey<String>('track-notifier-artwork'),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _placeholder(),
            )
          : _placeholder(),
    );
  }

  Widget _placeholder() {
    return Center(
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: 0.45),
          border: Border.all(color: Skin.screenBorder),
        ),
        child: const Center(
          child: SkinIcon(SkinIconType.logo, size: 22, color: Colors.white),
        ),
      ),
    );
  }
}

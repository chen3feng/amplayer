/// Formats a duration as `m:ss` (or `--:--` when unknown).
String fmtDuration(Duration? d) {
  if (d == null) return '--:--';
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Playback state shown in the desktop window title.
enum PlaybackStatus { stopped, playing, paused }

/// Winamp-style window title for the current track and playback state:
///
/// * no track: `amplayer`
/// * playing: `Artist - Title - amplayer`
/// * paused: `Artist - Title [Paused] - amplayer`
/// * stopped: `Artist - Title [Stopped] - amplayer`
///
/// [trackTitle] is `Track.displayTitle` ("Artist - Title", or just the title
/// when the artist is unknown), or null when there is no current track.
String formatWindowTitle({
  required String? trackTitle,
  required PlaybackStatus status,
}) {
  const appName = 'amplayer';
  if (trackTitle == null || trackTitle.isEmpty) return appName;
  final stateSuffix = switch (status) {
    PlaybackStatus.playing => '',
    PlaybackStatus.paused => ' [Paused]',
    PlaybackStatus.stopped => ' [Stopped]',
  };
  return '$trackTitle$stateSuffix - $appName';
}

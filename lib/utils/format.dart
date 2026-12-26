/// Formats a duration as `m:ss` (or `--:--` when unknown).
String fmtDuration(Duration? d) {
  if (d == null) return '--:--';
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// Formats the remaining playback time Winamp-style as `-MM:SS` (minutes
/// zero-padded to at least two digits). Returns `--:--` when the duration is
/// unknown or zero.
String fmtRemaining(Duration position, Duration duration) {
  if (duration <= Duration.zero) return '--:--';
  final remainingMs = duration.inMilliseconds - position.inMilliseconds;
  final total = remainingMs <= 0 ? 0 : remainingMs ~/ 1000;
  final m = total ~/ 60;
  final s = total % 60;
  return '-${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// Parses a "jump to time" input: either `mm:ss` or a plain number of
/// seconds. Returns null when the input is not a valid non-negative time.
Duration? parseTimeInput(String input) {
  final t = input.trim();
  if (t.isEmpty) return null;
  if (!t.contains(':')) {
    if (!RegExp(r'^\d+$').hasMatch(t)) return null;
    final seconds = int.tryParse(t);
    if (seconds == null) return null;
    return Duration(seconds: seconds);
  }
  final parts = t.split(':');
  if (parts.length != 2) return null;
  final mm = parts[0];
  final ss = parts[1];
  if (!RegExp(r'^\d+$').hasMatch(mm) || !RegExp(r'^\d{1,2}$').hasMatch(ss)) {
    return null;
  }
  final minutes = int.tryParse(mm);
  final seconds = int.tryParse(ss);
  if (minutes == null || seconds == null || seconds >= 60) return null;
  return Duration(minutes: minutes, seconds: seconds);
}

import 'dart:math' show pow;

import '../models/track.dart';

/// Loudness compensation mode for ReplayGain tags.
enum ReplayGainMode { off, track, album }

/// ReplayGain values parsed from a track's tags.
///
/// Gains are in decibels (e.g. `-7.23` for `-7.23 dB`); peaks are linear
/// sample amplitudes (e.g. `0.9883`).
class ReplayGainTags {
  final double? trackGainDb;
  final double? trackPeak;
  final double? albumGainDb;
  final double? albumPeak;

  const ReplayGainTags({
    this.trackGainDb,
    this.trackPeak,
    this.albumGainDb,
    this.albumPeak,
  });

  bool get isEmpty =>
      trackGainDb == null &&
      trackPeak == null &&
      albumGainDb == null &&
      albumPeak == null;
}

/// Parses a ReplayGain gain value such as `-7.23 dB`, `+2.5dB` or `-7.23`.
///
/// Returns `null` for blank, malformed or non-finite values.
double? parseReplayGainGain(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  s = s.replaceFirst(RegExp(r'\s*dB\s*$', caseSensitive: false), '').trim();
  if (s.isEmpty) return null;
  // Tolerate a comma decimal separator used by some tagged files.
  if (s.contains(',') && !s.contains('.')) s = s.replaceAll(',', '.');
  final value = double.tryParse(s);
  if (value == null || !value.isFinite) return null;
  return value;
}

/// Parses a ReplayGain peak value such as `0.9883`.
///
/// Peaks are positive linear amplitudes; invalid or non-positive values are
/// ignored.
double? parseReplayGainPeak(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  if (s.contains(',') && !s.contains('.')) s = s.replaceAll(',', '.');
  final value = double.tryParse(s);
  if (value == null || !value.isFinite || value <= 0) return null;
  return value;
}

/// Linear playback gain multiplier for [mode] and the given ReplayGain tags.
///
/// Returns 1.0 when ReplayGain is off or no usable gain tag is present. In
/// track mode the track gain is used (falling back to album gain); in album
/// mode the album gain is used (falling back to track gain). The multiplier is
/// capped so `multiplier * peak <= 1.0` whenever a valid peak is known,
/// preventing clipping.
double replayGainMultiplier({
  required ReplayGainMode mode,
  double? trackGainDb,
  double? trackPeak,
  double? albumGainDb,
  double? albumPeak,
}) {
  if (mode == ReplayGainMode.off) return 1.0;

  double? gainDb;
  double? peak;
  if (mode == ReplayGainMode.track) {
    if (trackGainDb != null) {
      gainDb = trackGainDb;
      peak = trackPeak ?? albumPeak;
    } else if (albumGainDb != null) {
      gainDb = albumGainDb;
      peak = albumPeak ?? trackPeak;
    }
  } else {
    if (albumGainDb != null) {
      gainDb = albumGainDb;
      peak = albumPeak ?? trackPeak;
    } else if (trackGainDb != null) {
      gainDb = trackGainDb;
      peak = trackPeak ?? albumPeak;
    }
  }
  if (gainDb == null || !gainDb.isFinite) return 1.0;

  var multiplier = pow(10, gainDb / 20).toDouble();
  if (!multiplier.isFinite || multiplier <= 0) return 1.0;
  if (peak != null && peak.isFinite && peak > 0) {
    final limit = 1.0 / peak;
    if (multiplier > limit) multiplier = limit;
  }
  return multiplier;
}

/// Convenience wrapper applying [replayGainMultiplier] to a [Track]'s tags.
double replayGainMultiplierForTrack(Track? track, ReplayGainMode mode) {
  if (track == null || mode == ReplayGainMode.off) return 1.0;
  return replayGainMultiplier(
    mode: mode,
    trackGainDb: track.replayGainTrackDb,
    trackPeak: track.replayGainTrackPeak,
    albumGainDb: track.replayGainAlbumDb,
    albumPeak: track.replayGainAlbumPeak,
  );
}

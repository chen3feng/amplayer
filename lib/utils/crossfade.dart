/// Pure timing logic for crossfading between two tracks.
///
/// The outgoing track's audible content ends at [contentEnd] on the engine
/// clock. A crossfade starts the incoming voice [fadeDuration] before that
/// point (at [CrossfadeSchedule.nextStartAt]) and fades the outgoing voice to
/// silence over [CrossfadeSchedule.fadeDuration]. The incoming voice becomes
/// the active track when the outgoing voice stops at
/// [CrossfadeSchedule.commitAt].
class CrossfadeSchedule {
  const CrossfadeSchedule({
    required this.nextStartAt,
    required this.fadeDuration,
    required this.commitAt,
    required this.immediate,
  });

  /// Absolute engine time at which the incoming voice starts (at volume 0).
  final Duration nextStartAt;

  /// Length of the volume ramps (outgoing 1 → 0, incoming 0 → 1).
  final Duration fadeDuration;

  /// Absolute engine time at which the outgoing voice ends and the incoming
  /// voice takes over as the current track.
  final Duration commitAt;

  /// True when there was less than a full [fadeDuration] left, so the fade
  /// starts immediately and is shortened to fit.
  final bool immediate;

  @override
  bool operator ==(Object other) =>
      other is CrossfadeSchedule &&
      other.nextStartAt == nextStartAt &&
      other.fadeDuration == fadeDuration &&
      other.commitAt == commitAt &&
      other.immediate == immediate;

  @override
  int get hashCode =>
      Object.hash(nextStartAt, fadeDuration, commitAt, immediate);

  @override
  String toString() =>
      'CrossfadeSchedule(nextStartAt: $nextStartAt, '
      'fadeDuration: $fadeDuration, commitAt: $commitAt, '
      'immediate: $immediate)';
}

/// Computes the engine-clock schedule for a crossfade to the next track, or
/// `null` when the current track is too close to its end to start one.
///
/// [minLead] is the minimum time between starting the incoming voice and the
/// outgoing voice's end; closer than that, the normal completion path is used
/// instead (matching the gapless fallback).
CrossfadeSchedule? planCrossfade({
  required Duration engineNow,
  required Duration contentEnd,
  required Duration fadeDuration,
  Duration minLead = const Duration(milliseconds: 60),
}) {
  if (fadeDuration <= Duration.zero) return null;
  final remaining = contentEnd - engineNow;
  if (remaining <= minLead) return null;
  if (remaining >= fadeDuration + minLead) {
    return CrossfadeSchedule(
      nextStartAt: contentEnd - fadeDuration,
      fadeDuration: fadeDuration,
      commitAt: contentEnd,
      immediate: false,
    );
  }
  // Less than a full fade remains (e.g. the next track finished loading late):
  // start immediately and fit the fade into the remaining time.
  return CrossfadeSchedule(
    nextStartAt: engineNow,
    fadeDuration: remaining,
    commitAt: contentEnd,
    immediate: true,
  );
}

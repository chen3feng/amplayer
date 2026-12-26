import 'package:flutter/foundation.dart';

import '../state/player_controller.dart' show LoopMode;
import '../utils/format.dart' show PlaybackStatus;

/// A remote media command coming from the OS: hardware media keys, macOS
/// Control Center, MPRIS clients, etc.
enum MediaCommandType {
  play,
  pause,
  togglePlayPause,
  next,
  previous,
  stop,
  seek,
  setVolume,
  setShuffle,
  setLoopStatus,
}

/// A command from the system media controls with its optional payload.
@immutable
class MediaCommand {
  const MediaCommand(
    this.type, {
    this.position,
    this.volume,
    this.shuffle,
    this.loopMode,
  });

  final MediaCommandType type;
  final Duration? position;
  final double? volume;
  final bool? shuffle;
  final LoopMode? loopMode;

  factory MediaCommand.seek(Duration position) =>
      MediaCommand(MediaCommandType.seek, position: position);

  factory MediaCommand.setVolume(double volume) =>
      MediaCommand(MediaCommandType.setVolume, volume: volume);

  factory MediaCommand.setShuffle(bool shuffle) =>
      MediaCommand(MediaCommandType.setShuffle, shuffle: shuffle);

  factory MediaCommand.setLoopStatus(LoopMode loopMode) =>
      MediaCommand(MediaCommandType.setLoopStatus, loopMode: loopMode);

  /// Parses a command sent by the macOS runner over the method channel.
  static MediaCommand? fromPlatformArguments(Object? arguments) {
    if (arguments is! Map) return null;
    switch (arguments['command']) {
      case 'play':
        return const MediaCommand(MediaCommandType.play);
      case 'pause':
        return const MediaCommand(MediaCommandType.pause);
      case 'togglePlayPause':
        return const MediaCommand(MediaCommandType.togglePlayPause);
      case 'next':
        return const MediaCommand(MediaCommandType.next);
      case 'previous':
        return const MediaCommand(MediaCommandType.previous);
      case 'stop':
        return const MediaCommand(MediaCommandType.stop);
      case 'seek':
        final ms = arguments['positionMs'];
        if (ms is! num) return null;
        return MediaCommand.seek(Duration(milliseconds: ms.round()));
      default:
        return null;
    }
  }

  @override
  String toString() => 'MediaCommand($type)';
}

/// Snapshot of the player state exposed to system media controls.
@immutable
class NowPlayingState {
  const NowPlayingState({
    this.trackId,
    this.title = '',
    this.artist = '',
    this.album = '',
    this.duration = Duration.zero,
    this.position = Duration.zero,
    this.status = PlaybackStatus.stopped,
    this.canSeek = false,
    this.canGoNext = false,
    this.canGoPrevious = false,
    this.volume = 1.0,
    this.loopMode = LoopMode.off,
    this.shuffle = false,
  });

  static const empty = NowPlayingState();

  final String? trackId;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final Duration position;
  final PlaybackStatus status;
  final bool canSeek;
  final bool canGoNext;
  final bool canGoPrevious;
  final double volume;
  final LoopMode loopMode;
  final bool shuffle;

  bool get hasTrack => trackId != null;
  bool get playing => status == PlaybackStatus.playing;
  bool get hasSource => status != PlaybackStatus.stopped;

  /// Whether anything other than the playback position differs from [other].
  bool differsInPresentation(NowPlayingState other) =>
      trackId != other.trackId ||
      title != other.title ||
      artist != other.artist ||
      album != other.album ||
      duration != other.duration ||
      status != other.status ||
      canSeek != other.canSeek ||
      canGoNext != other.canGoNext ||
      canGoPrevious != other.canGoPrevious ||
      (volume - other.volume).abs() > 0.0001 ||
      loopMode != other.loopMode ||
      shuffle != other.shuffle;

  /// Payload sent to the macOS runner (and any other method-channel backend).
  Map<String, Object?> toPlatformMap() => {
    'hasTrack': hasTrack,
    'title': title,
    'artist': artist,
    'album': album,
    'durationMs': duration.inMilliseconds,
    'positionMs': position.inMilliseconds,
    'status': status.name,
    'playing': playing,
    'canSeek': canSeek,
    'canGoNext': canGoNext,
    'canGoPrevious': canGoPrevious,
  };

  @override
  String toString() =>
      'NowPlayingState(track: $trackId, title: $title, '
      'position: $position/$duration, status: $status)';
}

/// Platform transport that publishes now-playing state to the OS and forwards
/// remote commands back to the app.
abstract class MediaKeysBackend {
  void setCommandHandler(Future<void> Function(MediaCommand command)? handler);
  Future<void> update(NowPlayingState state);
  Future<void> dispose();
}

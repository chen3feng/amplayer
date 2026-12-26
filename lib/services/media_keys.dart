import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../state/player_controller.dart';
import '../utils/format.dart' show PlaybackStatus;
import 'media_keys_mpris.dart';
import 'now_playing.dart';

/// Bridges [PlayerController] to the macOS runner's MediaPlayer integration
/// (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`).
///
/// The Dart side pushes state with `updateNowPlaying`; the runner sends
/// `onCommand` method calls back for remote play/pause/next/previous/seek.
class MethodChannelMediaKeysBackend implements MediaKeysBackend {
  MethodChannelMediaKeysBackend({MethodChannel? channel})
    : _channel = channel ?? defaultChannel {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  static const MethodChannel defaultChannel = MethodChannel(
    'amplayer/media_keys',
  );

  final MethodChannel _channel;
  Future<void> Function(MediaCommand command)? _commandHandler;

  @override
  void setCommandHandler(Future<void> Function(MediaCommand command)? handler) {
    _commandHandler = handler;
  }

  Future<Object?> _handleMethodCall(MethodCall call) async {
    if (call.method != 'onCommand') return null;
    final command = MediaCommand.fromPlatformArguments(call.arguments);
    if (command == null) {
      debugPrint('Ignoring unknown media key command: ${call.arguments}');
      return null;
    }
    final handler = _commandHandler;
    if (handler != null) await handler(command);
    return null;
  }

  @override
  Future<void> update(NowPlayingState state) {
    return _channel.invokeMethod<void>(
      'updateNowPlaying',
      state.toPlatformMap(),
    );
  }

  @override
  Future<void> dispose() async {
    _commandHandler = null;
    _channel.setMethodCallHandler(null);
  }
}

/// Keeps the OS now-playing surface in sync with [PlayerController] and
/// forwards remote media commands back to it.
///
/// Structural changes (track, play/pause/stop, seek, volume, shuffle, repeat)
/// are pushed immediately; position-only updates are throttled to
/// [positionInterval] to avoid flooding the platform channel or D-Bus.
class MediaKeysSync {
  MediaKeysSync(
    this._controller,
    this._backend, {
    DateTime Function()? clock,
    this.positionInterval = const Duration(seconds: 1),
  }) : _clock = clock ?? DateTime.now {
    _backend.setCommandHandler(_handleCommand);
    _controller.addListener(_onControllerChanged);
  }

  static const Duration _seekJumpThreshold = Duration(milliseconds: 750);

  final PlayerController _controller;
  final MediaKeysBackend _backend;
  final DateTime Function() _clock;
  final Duration positionInterval;

  NowPlayingState _last = NowPlayingState.empty;
  DateTime _lastPush = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;

  /// The state most recently pushed to the backend.
  NowPlayingState get state => _last;

  NowPlayingState _computeState() {
    final c = _controller;
    final track = c.currentTrack;
    final duration = c.duration > Duration.zero
        ? c.duration
        : (track?.duration ?? Duration.zero);
    final status = c.playbackStatus;
    // Radio streams report the current song through ICY metadata; prefer it
    // for now-playing surfaces, mirroring the Android/Windows media session.
    final meta = c.isStreamTrack ? c.streamMetadata : null;
    final hasMeta = meta != null && !meta.isEmpty;
    final title = hasMeta ? meta.title : (track?.title ?? '');
    final artist = (meta != null && meta.artist.isNotEmpty)
        ? meta.artist
        : (track?.artist ?? '');
    return NowPlayingState(
      trackId: track?.id,
      title: title,
      artist: artist,
      album: track?.album ?? '',
      duration: duration,
      position: c.position,
      status: status,
      canSeek:
          status != PlaybackStatus.stopped &&
          !c.isStreamTrack &&
          duration > Duration.zero,
      canGoNext: c.playlist.isNotEmpty,
      canGoPrevious: c.playlist.isNotEmpty,
      volume: c.volume,
      loopMode: c.repeat,
      shuffle: c.shuffle,
    );
  }

  /// Pushes the current controller state unconditionally (used at startup).
  Future<void> applyCurrent() {
    final next = _computeState();
    _last = next;
    _lastPush = _clock();
    return _updateSafely(next);
  }

  void _onControllerChanged() {
    if (_disposed) return;
    final next = _computeState();
    final now = _clock();
    final presentationChanged = next.differsInPresentation(_last);
    final jumped = _hasJumped(next.position, now);
    if (!presentationChanged && !jumped) {
      if (next.position == _last.position) return;
      if (now.difference(_lastPush) < positionInterval) return;
    }
    _push(next, now);
  }

  bool _hasJumped(Duration position, DateTime now) {
    var expected = _last.position;
    if (_last.playing) expected += now.difference(_lastPush);
    if (_last.duration > Duration.zero && expected > _last.duration) {
      expected = _last.duration;
    }
    return (position - expected).abs() > _seekJumpThreshold;
  }

  void _push(NowPlayingState state, DateTime now) {
    _last = state;
    _lastPush = now;
    unawaited(_updateSafely(state));
  }

  Future<void> _updateSafely(NowPlayingState state) async {
    try {
      await _backend.update(state);
    } catch (e) {
      // Native media integration is best-effort and must never break playback.
      debugPrint('Media keys update failed: $e');
    }
  }

  Future<void> _handleCommand(MediaCommand command) async {
    if (_disposed) return;
    final c = _controller;
    try {
      switch (command.type) {
        case MediaCommandType.play:
          await c.playOrResume();
        case MediaCommandType.pause:
          await c.pause();
        case MediaCommandType.togglePlayPause:
          await c.togglePlay();
        case MediaCommandType.next:
          await c.next();
        case MediaCommandType.previous:
          await c.previous();
        case MediaCommandType.stop:
          await c.stop();
        case MediaCommandType.seek:
          final position = command.position;
          if (position != null) await c.seek(position);
        case MediaCommandType.setVolume:
          final volume = command.volume;
          if (volume != null) c.setVolume(volume);
        case MediaCommandType.setShuffle:
          final shuffle = command.shuffle;
          if (shuffle != null) c.setShuffle(shuffle);
        case MediaCommandType.setLoopStatus:
          final loopMode = command.loopMode;
          if (loopMode != null) c.setRepeat(loopMode);
      }
    } catch (e) {
      debugPrint('Media key command ${command.type} failed: $e');
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _controller.removeListener(_onControllerChanged);
    _backend.setCommandHandler(null);
    unawaited(_backend.dispose());
  }
}

/// Initializes system media controls on desktop platforms that don't go
/// through `audio_service`:
///
/// * macOS: native MediaPlayer framework via [MethodChannelMediaKeysBackend].
/// * Linux: MPRIS D-Bus service via [MprisMediaKeysBackend].
///
/// Android and Windows keep using [initBackgroundAudio] (media session / SMTC);
/// other platforms are a no-op.
///
/// Limitations: embedded cover art is not extracted yet, so the macOS runner
/// uses the application icon and Linux exposes the bundled app icon as
/// `mpris:artUrl`. Linux playback rate is fixed at 1.0 and OpenUri/Raise/Quit
/// are not supported.
Future<MediaKeysSync?> initMediaKeys(PlayerController controller) async {
  if (kIsWeb) return null;
  if (Platform.isMacOS) {
    final backend = MethodChannelMediaKeysBackend();
    final sync = MediaKeysSync(controller, backend);
    await sync.applyCurrent();
    return sync;
  }
  if (Platform.isLinux) {
    final backend = MprisMediaKeysBackend();
    try {
      await backend.start();
    } catch (e) {
      debugPrint('MPRIS init error: $e');
      return null;
    }
    final sync = MediaKeysSync(controller, backend);
    await sync.applyCurrent();
    return sync;
  }
  return null;
}

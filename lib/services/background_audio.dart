import 'dart:io' show Platform;
import 'dart:ui' show Color;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../state/player_controller.dart';

/// Bridges [PlayerController] to Android's media session so playback keeps
/// running in the background with lock-screen / notification controls.
class AmplayerAudioHandler extends BaseAudioHandler {
  AmplayerAudioHandler(this._c) {
    _c.addListener(_onControllerChanged);
    _push(force: true);
  }

  final PlayerController _c;
  DateTime _lastPush = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastTrackId;
  bool? _lastPlaying;
  Duration? _lastDuration;
  int? _lastIndex;
  String _lastQueueSig = '';

  @override
  Future<void> play() async => _c.playOrResume();

  @override
  Future<void> pause() async => _c.pause();

  @override
  Future<void> stop() async => _c.stop();

  @override
  Future<void> skipToNext() async => _c.next();

  @override
  Future<void> skipToPrevious() async => _c.previous();

  @override
  Future<void> seek(Duration position) async => _c.seek(position);

  String _queueSig() => _c.playlist.map((t) => t.id).join('|');

  void _onControllerChanged() {
    final now = DateTime.now();
    final t = _c.currentTrack;
    final structural =
        t?.id != _lastTrackId ||
        _c.playing != _lastPlaying ||
        _c.currentIndex != _lastIndex ||
        _c.duration != _lastDuration ||
        _queueSig() != _lastQueueSig;
    // Position ticks arrive ~5x/s; only refresh the notification for them
    // about once a second.
    if (!structural &&
        now.difference(_lastPush) < const Duration(milliseconds: 900)) {
      return;
    }
    _push(force: structural);
  }

  void _push({bool force = false}) {
    final c = _c;
    final t = c.currentTrack;
    _lastPush = DateTime.now();
    _lastTrackId = t?.id;
    _lastPlaying = c.playing;
    _lastDuration = c.duration;
    _lastIndex = c.currentIndex;

    final sig = _queueSig();
    if (sig != _lastQueueSig) {
      _lastQueueSig = sig;
      queue.add([
        for (final tr in c.playlist)
          MediaItem(
            id: tr.id,
            title: tr.title,
            artist: tr.artist.isEmpty ? null : tr.artist,
            album: tr.album,
            duration: tr.duration,
          ),
      ]);
    }

    if (t != null) {
      final meta = c.isStreamTrack ? c.streamMetadata : null;
      final title = (meta != null && !meta.isEmpty) ? meta.title : t.title;
      final artist = (meta != null && meta.artist.isNotEmpty)
          ? meta.artist
          : (t.artist.isEmpty ? null : t.artist);
      mediaItem.add(
        MediaItem(
          id: t.id,
          title: title,
          artist: artist,
          album: t.album,
          genre: t.genre,
          duration: c.duration > Duration.zero ? c.duration : t.duration,
          extras: {'path': t.path},
        ),
      );
    } else {
      mediaItem.add(null);
    }

    final processing = (c.playing || c.hasSource)
        ? AudioProcessingState.ready
        : AudioProcessingState.idle;

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          if (c.playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processing,
        playing: c.playing,
        updatePosition: c.position,
        bufferedPosition: c.duration,
        speed: 1.0,
        queueIndex: c.currentIndex >= 0 ? c.currentIndex : null,
        repeatMode: switch (c.repeat) {
          LoopMode.one => AudioServiceRepeatMode.one,
          LoopMode.all => AudioServiceRepeatMode.all,
          LoopMode.off => AudioServiceRepeatMode.none,
        },
        shuffleMode: c.shuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }
}

/// Initializes the platform media session: Android's notification/lock-screen
/// controls and Windows' System Media Transport Controls (taskbar media
/// overlay and hardware media keys). No-op on other platforms.
Future<void> initBackgroundAudio(PlayerController c) async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isWindows)) return;
  try {
    await AudioService.init(
      builder: () => AmplayerAudioHandler(c),
      config: const AudioServiceConfig(
        // Also used as the SMTC app id on Windows.
        androidNotificationChannelId: 'com.chen3feng.amplayer.playback',
        androidNotificationChannelName: 'Playback',
        androidNotificationChannelDescription: 'amplayer playback controls',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        notificationColor: Color(0xFF101317),
      ),
    );
  } catch (e) {
    debugPrint('Background audio init error: $e');
  }
}

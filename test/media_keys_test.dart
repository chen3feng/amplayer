import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/models/track.dart';
import 'package:amplayer/services/media_keys.dart';
import 'package:amplayer/services/media_keys_mpris.dart';
import 'package:amplayer/services/now_playing.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/format.dart';
import 'package:amplayer/utils/icy.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false)
    ..playlist.clear()
    ..currentIndex = -1;
}

Track _track(String id, String title) => Track(
  id: id,
  title: title,
  artist: 'Artist $id',
  album: 'Album $id',
  path: '/music/$id.mp3',
  duration: const Duration(minutes: 4),
);

class _FakeBackend implements MediaKeysBackend {
  final updates = <NowPlayingState>[];
  Future<void> Function(MediaCommand command)? _handler;

  @override
  void setCommandHandler(Future<void> Function(MediaCommand command)? handler) {
    _handler = handler;
  }

  @override
  Future<void> update(NowPlayingState state) async {
    updates.add(state);
  }

  Future<void> send(MediaCommand command) async {
    final handler = _handler;
    if (handler != null) await handler(command);
  }

  @override
  Future<void> dispose() async {
    _handler = null;
  }
}

NowPlayingState _playingState({
  String trackId = 'a',
  Duration position = Duration.zero,
  Duration duration = const Duration(minutes: 4),
}) => NowPlayingState(
  trackId: trackId,
  title: 'Title $trackId',
  artist: 'Artist $trackId',
  album: 'Album $trackId',
  duration: duration,
  position: position,
  status: PlaybackStatus.playing,
  canSeek: true,
  canGoNext: true,
  canGoPrevious: true,
  volume: 0.8,
);

class _RecordingMprisPlayer extends MprisMediaPlayer {
  _RecordingMprisPlayer({
    required super.onCommand,
    super.artworkUrl,
    super.clock,
  });

  final propertyChanges = <Map<String, DBusValue>>[];
  final seeked = <int>[];

  @override
  Future<void> emitPropertiesChanged(
    String interface, {
    Map<String, DBusValue> changedProperties = const {},
    List<String> invalidatedProperties = const [],
  }) async {
    propertyChanges.add(Map.of(changedProperties));
  }

  @override
  Future<void> emitSignal(
    String interface,
    String name, [
    Iterable<DBusValue> values = const [],
  ]) async {
    if (name == 'Seeked') {
      seeked.add((values.single as DBusInt64).value);
    }
  }
}

DBusMethodCall _call(
  String interface,
  String name, [
  List<DBusValue> values = const [],
]) => DBusMethodCall(
  sender: ':1.42',
  interface: interface,
  name: name,
  values: values,
);

Future<DBusValue> _property(
  MprisMediaPlayer player,
  String interface,
  String name,
) async {
  final response = await player.getProperty(interface, name);
  expect(response, isA<DBusGetPropertyResponse>());
  return (response as DBusGetPropertyResponse).values.single.asVariant();
}

Future<Map<String, DBusValue>> _allProperties(
  MprisMediaPlayer player,
  String interface,
) async {
  final response = await player.getAllProperties(interface);
  expect(response, isA<DBusGetAllPropertiesResponse>());
  return (response as DBusGetAllPropertiesResponse).values.single
      .asStringVariantDict();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MediaKeysSync', () {
    test('publishes track metadata and play state changes', () async {
      final c = await _testController();
      c.playlist.addAll([_track('a', 'Alpha'), _track('b', 'Beta')]);
      final backend = _FakeBackend();
      final sync = MediaKeysSync(c, backend);

      await sync.applyCurrent();
      expect(backend.updates, hasLength(1));
      expect(backend.updates.last.hasTrack, isFalse);
      expect(backend.updates.last.status, PlaybackStatus.stopped);

      await c.playIndex(0);
      final playing = backend.updates.last;
      expect(playing.trackId, 'a');
      expect(playing.title, 'Alpha');
      expect(playing.artist, 'Artist a');
      expect(playing.album, 'Album a');
      expect(playing.duration, const Duration(minutes: 4));
      expect(playing.status, PlaybackStatus.playing);
      expect(playing.playing, isTrue);
      expect(playing.canSeek, isTrue);
      expect(playing.canGoNext, isTrue);
      expect(playing.canGoPrevious, isTrue);

      await c.pause();
      expect(backend.updates.last.status, PlaybackStatus.paused);
      expect(backend.updates.last.hasSource, isTrue);

      await c.stop();
      expect(backend.updates.last.status, PlaybackStatus.stopped);
      expect(backend.updates.last.canSeek, isFalse);
      expect(backend.updates.last.position, Duration.zero);

      sync.dispose();
    });

    test('forwards remote commands to the player controller', () async {
      final c = await _testController();
      c.playlist.addAll([_track('a', 'Alpha'), _track('b', 'Beta')]);
      final backend = _FakeBackend();
      final sync = MediaKeysSync(c, backend);
      await sync.applyCurrent();

      await backend.send(const MediaCommand(MediaCommandType.play));
      expect(c.playing, isTrue);
      expect(c.currentIndex, 0);

      await backend.send(const MediaCommand(MediaCommandType.pause));
      expect(c.playing, isFalse);

      await backend.send(const MediaCommand(MediaCommandType.togglePlayPause));
      expect(c.playing, isTrue);

      await backend.send(MediaCommand.seek(const Duration(seconds: 42)));
      expect(c.position, const Duration(seconds: 42));

      await backend.send(const MediaCommand(MediaCommandType.next));
      expect(c.currentIndex, 1);

      await backend.send(const MediaCommand(MediaCommandType.previous));
      expect(c.currentIndex, 0);

      await backend.send(MediaCommand.setVolume(0.35));
      expect(c.volume, closeTo(0.35, 0.0001));

      await backend.send(MediaCommand.setShuffle(true));
      expect(c.shuffle, isTrue);

      await backend.send(MediaCommand.setLoopStatus(LoopMode.all));
      expect(c.repeat, LoopMode.all);

      await backend.send(const MediaCommand(MediaCommandType.stop));
      expect(c.playing, isFalse);
      expect(c.playbackStatus, PlaybackStatus.stopped);
      expect(backend.updates.last.status, PlaybackStatus.stopped);

      sync.dispose();
    });

    test('uses ICY metadata and disables seeking for radio streams', () async {
      final c = await _testController();
      c.playlist.add(
        Track.fromStreamUrl(
          'https://radio.example/stream',
          title: 'Radio Station',
        ),
      );
      final backend = _FakeBackend();
      final sync = MediaKeysSync(c, backend);
      await sync.applyCurrent();

      await c.playIndex(0);
      var state = backend.updates.last;
      expect(state.title, 'Radio Station');
      expect(state.artist, 'Unknown Artist');
      expect(state.duration, Duration.zero);
      expect(state.canSeek, isFalse);
      expect(state.status, PlaybackStatus.playing);

      c.streamMetadata = IcyMetadata.fromStreamTitle('DJ - Live Song');
      c.setVolume(c.volume);
      state = backend.updates.last;
      expect(state.title, 'Live Song');
      expect(state.artist, 'DJ');
      expect(state.canSeek, isFalse);

      sync.dispose();
    });

    test('throttles position ticks but pushes seeks immediately', () async {
      var now = DateTime(2026, 1, 1, 12);
      final c = await _testController();
      c.playlist.add(_track('a', 'Alpha'));
      final backend = _FakeBackend();
      final sync = MediaKeysSync(c, backend, clock: () => now);
      await sync.applyCurrent();

      await c.playIndex(0);
      final countAfterPlay = backend.updates.length;
      expect(backend.updates.last.position, Duration.zero);

      // A position tick less than a second after the last push is dropped.
      now = now.add(const Duration(milliseconds: 200));
      await c.seek(const Duration(milliseconds: 200));
      expect(backend.updates, hasLength(countAfterPlay));

      // Once the interval has elapsed the position is pushed.
      now = now.add(const Duration(milliseconds: 900));
      await c.seek(const Duration(milliseconds: 1100));
      expect(backend.updates, hasLength(countAfterPlay + 1));
      expect(backend.updates.last.position, const Duration(milliseconds: 1100));

      // A discontinuous jump (seek) is pushed without waiting for the interval.
      now = now.add(const Duration(milliseconds: 50));
      await c.seek(const Duration(seconds: 90));
      expect(backend.updates, hasLength(countAfterPlay + 2));
      expect(backend.updates.last.position, const Duration(seconds: 90));

      // Unrelated notifications that don't change the exposed state are ignored.
      c.setVolume(c.volume);
      expect(backend.updates, hasLength(countAfterPlay + 2));

      sync.dispose();
    });
  });

  group('MethodChannelMediaKeysBackend', () {
    const channel = MethodChannel('amplayer/media_keys_test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<MethodCall> calls;

    setUp(() {
      calls = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('sends updateNowPlaying payloads to the runner', () async {
      final c = await _testController();
      c.playlist.add(_track('a', 'Alpha'));
      final backend = MethodChannelMediaKeysBackend(channel: channel);
      final sync = MediaKeysSync(c, backend);
      await sync.applyCurrent();

      expect(calls, hasLength(1));
      expect(calls.single.method, 'updateNowPlaying');
      final initial = calls.single.arguments as Map;
      expect(initial['hasTrack'], isFalse);
      expect(initial['playing'], isFalse);
      expect(initial['status'], 'stopped');

      await c.playIndex(0);
      await pumpEventQueue();
      expect(calls, hasLength(2));
      final playing = calls.last.arguments as Map;
      expect(calls.last.method, 'updateNowPlaying');
      expect(playing['hasTrack'], isTrue);
      expect(playing['title'], 'Alpha');
      expect(playing['artist'], 'Artist a');
      expect(playing['album'], 'Album a');
      expect(playing['durationMs'], const Duration(minutes: 4).inMilliseconds);
      expect(playing['positionMs'], 0);
      expect(playing['playing'], isTrue);
      expect(playing['status'], 'playing');
      expect(playing['canSeek'], isTrue);

      sync.dispose();
    });

    test('decodes remote commands from the runner', () async {
      final c = await _testController();
      c.playlist.addAll([_track('a', 'Alpha'), _track('b', 'Beta')]);
      final backend = MethodChannelMediaKeysBackend(channel: channel);
      final sync = MediaKeysSync(c, backend);
      await sync.applyCurrent();
      await c.playIndex(0);

      Future<void> sendCommand(String name, [Map<String, Object?>? args]) {
        return messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('onCommand', {'command': name, ...?args}),
          ),
          (_) {},
        );
      }

      await sendCommand('pause');
      await pumpEventQueue();
      expect(c.playing, isFalse);

      await sendCommand('play');
      await pumpEventQueue();
      expect(c.playing, isTrue);

      await sendCommand('togglePlayPause');
      await pumpEventQueue();
      expect(c.playing, isFalse);

      await sendCommand('next');
      await pumpEventQueue();
      expect(c.currentIndex, 1);

      await sendCommand('previous');
      await pumpEventQueue();
      expect(c.currentIndex, 0);

      await sendCommand('seek', {'positionMs': 12345});
      await pumpEventQueue();
      expect(c.position, const Duration(milliseconds: 12345));

      // Malformed or unknown commands are ignored.
      await sendCommand('seek', {'positionMs': 'nope'});
      await sendCommand('bogus');
      await pumpEventQueue();
      expect(c.position, const Duration(milliseconds: 12345));

      await sendCommand('stop');
      await pumpEventQueue();
      expect(c.playbackStatus, PlaybackStatus.stopped);

      sync.dispose();
    });
  });

  group('MPRIS object', () {
    late List<MediaCommand> commands;
    late DateTime now;

    _RecordingMprisPlayer makePlayer() => _RecordingMprisPlayer(
      onCommand: (command) async => commands.add(command),
      artworkUrl: 'file:///usr/share/amplayer/icon.png',
      clock: () => now,
    );

    setUp(() {
      commands = [];
      now = DateTime(2026, 1, 1, 12);
    });

    test('exposes root and initial player properties', () async {
      final player = makePlayer();
      final root = await _allProperties(player, mprisRootInterface);
      expect((root['Identity']! as DBusString).value, 'amplayer');
      expect((root['DesktopEntry']! as DBusString).value, 'amplayer');
      expect((root['CanQuit']! as DBusBoolean).value, isFalse);
      expect((root['CanRaise']! as DBusBoolean).value, isFalse);
      expect((root['HasTrackList']! as DBusBoolean).value, isFalse);

      final props = await _allProperties(player, mprisPlayerInterface);
      expect((props['PlaybackStatus']! as DBusString).value, 'Stopped');
      expect((props['CanControl']! as DBusBoolean).value, isTrue);
      expect((props['CanSeek']! as DBusBoolean).value, isFalse);
      expect((props['CanPause']! as DBusBoolean).value, isFalse);
      expect((props['CanPlay']! as DBusBoolean).value, isFalse);
      expect((props['Position']! as DBusInt64).value, 0);
      expect(props['Metadata']!.asStringVariantDict(), isEmpty);
    });

    test('publishes metadata, status and extrapolated position', () async {
      final player = makePlayer();
      await player.updateState(
        _playingState(position: const Duration(seconds: 5)),
      );

      final props = await _allProperties(player, mprisPlayerInterface);
      expect((props['PlaybackStatus']! as DBusString).value, 'Playing');
      expect((props['CanSeek']! as DBusBoolean).value, isTrue);
      expect((props['CanPause']! as DBusBoolean).value, isTrue);
      expect((props['CanGoNext']! as DBusBoolean).value, isTrue);
      expect((props['CanGoPrevious']! as DBusBoolean).value, isTrue);
      expect((props['Volume']! as DBusDouble).value, closeTo(0.8, 0.0001));

      final metadata = props['Metadata']!.asStringVariantDict();
      expect(
        (metadata['mpris:trackid']! as DBusObjectPath).value,
        '/com/chen3feng/amplayer/track/t_a',
      );
      expect((metadata['xesam:title']! as DBusString).value, 'Title a');
      expect(
        (metadata['xesam:artist']! as DBusArray).asStringArray().toList(),
        ['Artist a'],
      );
      expect((metadata['xesam:album']! as DBusString).value, 'Album a');
      expect(
        (metadata['mpris:length']! as DBusInt64).value,
        const Duration(minutes: 4).inMicroseconds,
      );
      expect(
        (metadata['mpris:artUrl']! as DBusString).value,
        'file:///usr/share/amplayer/icon.png',
      );

      now = now.add(const Duration(seconds: 2));
      final position = await _property(
        player,
        mprisPlayerInterface,
        'Position',
      );
      expect(
        (position as DBusInt64).value,
        const Duration(seconds: 7).inMicroseconds,
      );

      // While paused the reported position stops advancing.
      await player.updateState(
        NowPlayingState(
          trackId: 'a',
          title: 'Title a',
          artist: 'Artist a',
          album: 'Album a',
          duration: const Duration(minutes: 4),
          position: const Duration(seconds: 7),
          status: PlaybackStatus.paused,
          canSeek: true,
          canGoNext: true,
          canGoPrevious: true,
          volume: 0.8,
        ),
      );
      now = now.add(const Duration(seconds: 3));
      final pausedPosition = await _property(
        player,
        mprisPlayerInterface,
        'Position',
      );
      expect(
        (pausedPosition as DBusInt64).value,
        const Duration(seconds: 7).inMicroseconds,
      );
    });

    test('handles transport and seek methods', () async {
      final player = makePlayer();
      await player.updateState(
        _playingState(position: const Duration(seconds: 10)),
      );

      Future<DBusMethodResponse> call(
        String name, [
        List<DBusValue> values = const [],
      ]) => player.handleMethodCall(_call(mprisPlayerInterface, name, values));

      for (final entry in {
        'Play': MediaCommandType.play,
        'Pause': MediaCommandType.pause,
        'PlayPause': MediaCommandType.togglePlayPause,
        'Next': MediaCommandType.next,
        'Previous': MediaCommandType.previous,
        'Stop': MediaCommandType.stop,
      }.entries) {
        final response = await call(entry.key);
        expect(response, isA<DBusMethodSuccessResponse>());
        expect(commands.last.type, entry.value);
      }

      expect(
        await call('Seek', [
          DBusInt64(const Duration(seconds: 5).inMicroseconds),
        ]),
        isA<DBusMethodSuccessResponse>(),
      );
      expect(commands.last.type, MediaCommandType.seek);
      expect(commands.last.position, const Duration(seconds: 15));

      // Seek clamps to the track bounds.
      await call('Seek', [
        DBusInt64(-const Duration(seconds: 60).inMicroseconds),
      ]);
      expect(commands.last.position, Duration.zero);
      await call('Seek', [DBusInt64(const Duration(hours: 1).inMicroseconds)]);
      expect(commands.last.position, const Duration(minutes: 4));

      final trackId = DBusObjectPath('/com/chen3feng/amplayer/track/t_a');
      await call('SetPosition', [
        trackId,
        DBusInt64(const Duration(seconds: 30).inMicroseconds),
      ]);
      expect(commands.last.type, MediaCommandType.seek);
      expect(commands.last.position, const Duration(seconds: 30));

      // SetPosition for another track is ignored per the MPRIS spec.
      final before = commands.length;
      await call('SetPosition', [
        DBusObjectPath('/com/chen3feng/amplayer/track/t_other'),
        DBusInt64(const Duration(seconds: 12).inMicroseconds),
      ]);
      expect(commands, hasLength(before));

      expect(
        await call('Seek', [DBusInt32(1)]),
        isA<DBusMethodErrorResponse>(),
      );
      expect(
        await call('OpenUri', [DBusString('file:///music/a.mp3')]),
        isA<DBusMethodErrorResponse>(),
      );
      expect(await call('Bogus'), isA<DBusMethodErrorResponse>());

      // Unknown interfaces and root methods are rejected cleanly.
      expect(
        await player.handleMethodCall(_call('org.example.Unknown', 'Play')),
        isA<DBusMethodErrorResponse>(),
      );
      expect(
        await player.handleMethodCall(_call(mprisRootInterface, 'Raise')),
        isA<DBusMethodErrorResponse>(),
      );
    });

    test(
      'supports writable LoopStatus, Shuffle and Volume properties',
      () async {
        final player = makePlayer();
        await player.updateState(_playingState());

        Future<DBusMethodResponse> set(String name, DBusValue value) =>
            player.setProperty(mprisPlayerInterface, name, value);

        expect(
          await set('LoopStatus', DBusString('Track')),
          isA<DBusMethodSuccessResponse>(),
        );
        expect(commands.last.type, MediaCommandType.setLoopStatus);
        expect(commands.last.loopMode, LoopMode.one);

        expect(
          await set('Shuffle', DBusBoolean(true)),
          isA<DBusMethodSuccessResponse>(),
        );
        expect(commands.last.type, MediaCommandType.setShuffle);
        expect(commands.last.shuffle, isTrue);

        expect(
          await set('Volume', DBusDouble(0.5)),
          isA<DBusMethodSuccessResponse>(),
        );
        expect(commands.last.type, MediaCommandType.setVolume);
        expect(commands.last.volume, closeTo(0.5, 0.0001));

        expect(
          await set('LoopStatus', DBusString('Bogus')),
          isA<DBusMethodErrorResponse>(),
        );
        expect(
          await set('PlaybackStatus', DBusString('Playing')),
          isA<DBusMethodErrorResponse>(),
        );
        expect(
          await set('Rate', DBusDouble(1.0)),
          isA<DBusMethodSuccessResponse>(),
        );
        expect(
          await set('Rate', DBusDouble(2.0)),
          isA<DBusMethodErrorResponse>(),
        );
        expect(
          await set('Unknown', DBusBoolean(true)),
          isA<DBusMethodErrorResponse>(),
        );
      },
    );

    test('emits PropertiesChanged and Seeked only on real changes', () async {
      final player = makePlayer();
      await player.updateState(
        _playingState(position: const Duration(seconds: 5)),
      );
      expect(player.propertyChanges, hasLength(1));
      final first = player.propertyChanges.single;
      expect(
        first.keys,
        containsAll(['Metadata', 'PlaybackStatus', 'CanSeek']),
      );
      expect(player.seeked, isEmpty);

      // Extrapolated position tick: no signals.
      now = now.add(const Duration(seconds: 2));
      await player.updateState(
        _playingState(position: const Duration(seconds: 7)),
      );
      expect(player.propertyChanges, hasLength(1));
      expect(player.seeked, isEmpty);

      // Discontinuous position jump: Seeked only.
      await player.updateState(
        _playingState(position: const Duration(seconds: 60)),
      );
      expect(player.propertyChanges, hasLength(1));
      expect(player.seeked, [const Duration(seconds: 60).inMicroseconds]);

      // Track change: Metadata update, no Seeked.
      await player.updateState(
        _playingState(trackId: 'b', position: Duration.zero),
      );
      expect(player.propertyChanges, hasLength(2));
      expect(player.propertyChanges.last.keys, ['Metadata']);
      expect(player.seeked, hasLength(1));

      // Pause: PlaybackStatus only.
      await player.updateState(
        NowPlayingState(
          trackId: 'b',
          title: 'Title b',
          artist: 'Artist b',
          album: 'Album b',
          duration: const Duration(minutes: 4),
          position: Duration.zero,
          status: PlaybackStatus.paused,
          canSeek: true,
          canGoNext: true,
          canGoPrevious: true,
          volume: 0.8,
        ),
      );
      expect(player.propertyChanges, hasLength(3));
      expect(player.propertyChanges.last.keys, ['PlaybackStatus']);

      // Stop: no Seeked even though the position resets to zero.
      await player.updateState(
        NowPlayingState(
          trackId: 'b',
          title: 'Title b',
          artist: 'Artist b',
          album: 'Album b',
          duration: const Duration(minutes: 4),
          status: PlaybackStatus.stopped,
          volume: 0.8,
        ),
      );
      expect(player.seeked, hasLength(1));
      expect(
        (await _property(
          player,
          mprisPlayerInterface,
          'CanSeek',
        ) as DBusBoolean).value,
        isFalse,
      );
    });

    test('advertises MPRIS interfaces via introspection', () {
      final player = makePlayer();
      final interfaces = player.introspect();
      final names = interfaces.map((i) => i.name).toList();
      expect(names, containsAll([mprisRootInterface, mprisPlayerInterface]));
      final playerInterface = interfaces.firstWhere(
        (i) => i.name == mprisPlayerInterface,
      );
      expect(
        playerInterface.methods.map((m) => m.name),
        containsAll([
          'Play',
          'Pause',
          'PlayPause',
          'Stop',
          'Next',
          'Previous',
          'Seek',
          'SetPosition',
        ]),
      );
      expect(
        playerInterface.properties.map((p) => p.name),
        containsAll(['PlaybackStatus', 'Metadata', 'Position', 'CanSeek']),
      );
      expect(playerInterface.signals.map((s) => s.name), contains('Seeked'));
    });

    test('maps playback status and loop status helpers', () {
      expect(mprisPlaybackStatus(PlaybackStatus.playing), 'Playing');
      expect(mprisPlaybackStatus(PlaybackStatus.paused), 'Paused');
      expect(mprisPlaybackStatus(PlaybackStatus.stopped), 'Stopped');
      expect(mprisLoopStatus(LoopMode.off), 'None');
      expect(mprisLoopStatus(LoopMode.all), 'Playlist');
      expect(mprisLoopStatus(LoopMode.one), 'Track');
      expect(parseMprisLoopStatus('Track'), LoopMode.one);
      expect(parseMprisLoopStatus('Nope'), isNull);
    });
  });

  group('MediaCommand.fromPlatformArguments', () {
    test('parses valid commands and rejects malformed ones', () {
      expect(
        MediaCommand.fromPlatformArguments({'command': 'play'})?.type,
        MediaCommandType.play,
      );
      expect(
        MediaCommand.fromPlatformArguments({
          'command': 'seek',
          'positionMs': 1500,
        })?.position,
        const Duration(milliseconds: 1500),
      );
      expect(MediaCommand.fromPlatformArguments({'command': 'seek'}), isNull);
      expect(MediaCommand.fromPlatformArguments({'command': 'nope'}), isNull);
      expect(MediaCommand.fromPlatformArguments('play'), isNull);
    });
  });
}

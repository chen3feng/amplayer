import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:path/path.dart' as p;

import '../state/player_controller.dart' show LoopMode;
import '../utils/format.dart' show PlaybackStatus;
import 'now_playing.dart';

const String mprisBusName = 'org.mpris.MediaPlayer2.amplayer';
const String mprisObjectPath = '/org/mpris/MediaPlayer2';
const String mprisRootInterface = 'org.mpris.MediaPlayer2';
const String mprisPlayerInterface = 'org.mpris.MediaPlayer2.Player';

/// MPRIS playback status string for [status].
String mprisPlaybackStatus(PlaybackStatus status) => switch (status) {
  PlaybackStatus.playing => 'Playing',
  PlaybackStatus.paused => 'Paused',
  PlaybackStatus.stopped => 'Stopped',
};

/// MPRIS LoopStatus string for [mode].
String mprisLoopStatus(LoopMode mode) => switch (mode) {
  LoopMode.off => 'None',
  LoopMode.all => 'Playlist',
  LoopMode.one => 'Track',
};

/// Parses an MPRIS LoopStatus string, returning null when invalid.
LoopMode? parseMprisLoopStatus(String value) => switch (value) {
  'None' => LoopMode.off,
  'Playlist' => LoopMode.all,
  'Track' => LoopMode.one,
  _ => null,
};

/// Path of the bundled Linux app icon, used as MPRIS artwork.
String? defaultMprisArtworkUrl() {
  try {
    final exe = Platform.resolvedExecutable;
    final icon = p.join(
      p.dirname(exe),
      'data',
      'icons',
      'hicolor',
      '256x256',
      'apps',
      'com.chen3feng.amplayer.png',
    );
    if (!File(icon).existsSync()) return null;
    return Uri.file(icon).toString();
  } catch (_) {
    return null;
  }
}

/// Publishes player state as an MPRIS D-Bus service on the session bus.
class MprisMediaKeysBackend implements MediaKeysBackend {
  MprisMediaKeysBackend({
    DBusClient? client,
    String? artworkUrl,
    DateTime Function()? clock,
  }) : this._(client, artworkUrl, clock);

  MprisMediaKeysBackend._(this._client, this._artworkUrl, this._clock);

  DBusClient? _client;
  final String? _artworkUrl;
  final DateTime Function()? _clock;
  MprisMediaPlayer? _object;
  Future<void> Function(MediaCommand command)? _commandHandler;

  /// Connects to the session bus and exports the MPRIS object.
  Future<void> start() async {
    final client = _client ?? DBusClient.session();
    _client = client;
    final reply = await client.requestName(
      mprisBusName,
      flags: const {DBusRequestNameFlag.doNotQueue},
    );
    if (reply != DBusRequestNameReply.primaryOwner &&
        reply != DBusRequestNameReply.alreadyOwner) {
      await client.close();
      _client = null;
      throw StateError('MPRIS bus name $mprisBusName is already owned');
    }
    final object = MprisMediaPlayer(
      onCommand: (command) async {
        final handler = _commandHandler;
        if (handler != null) await handler(command);
      },
      artworkUrl: _artworkUrl ?? defaultMprisArtworkUrl(),
      clock: _clock,
    );
    _object = object;
    await client.registerObject(object);
  }

  @override
  void setCommandHandler(Future<void> Function(MediaCommand command)? handler) {
    _commandHandler = handler;
  }

  @override
  Future<void> update(NowPlayingState state) async {
    final object = _object;
    if (object == null) return;
    await object.updateState(state);
  }

  @override
  Future<void> dispose() async {
    final object = _object;
    final client = _client;
    _object = null;
    _client = null;
    _commandHandler = null;
    if (client == null) return;
    try {
      if (object != null) await client.unregisterObject(object);
    } catch (_) {}
    try {
      await client.releaseName(mprisBusName);
    } catch (_) {}
    await client.close();
  }
}

/// Exported `org.mpris.MediaPlayer2` / `org.mpris.MediaPlayer2.Player` object.
///
/// Kept independent of the bus connection so the D-Bus surface can be unit
/// tested by calling [handleMethodCall], [getProperty], [setProperty] and
/// [getAllProperties] directly.
class MprisMediaPlayer extends DBusObject {
  MprisMediaPlayer({
    required this.onCommand,
    this.artworkUrl,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       super(DBusObjectPath(mprisObjectPath));

  static const _noTrackId = DBusObjectPath.unchecked(
    '/org/mpris/MediaPlayer2/TrackList/NoTrack',
  );
  static const _seekJumpThreshold = Duration(milliseconds: 750);

  final Future<void> Function(MediaCommand command) onCommand;
  final String? artworkUrl;
  final DateTime Function() _clock;

  NowPlayingState _state = NowPlayingState.empty;
  DateTime _stateAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// The latest state pushed by the Dart sync layer.
  NowPlayingState get state => _state;

  /// Current position extrapolated from the last state while playing.
  Duration currentPosition() => _positionAt(_state, _stateAt, _clock());

  Duration _positionAt(NowPlayingState state, DateTime at, DateTime now) {
    var position = state.position;
    if (state.playing) {
      position += now.difference(at);
    }
    if (position < Duration.zero) return Duration.zero;
    if (state.duration > Duration.zero && position > state.duration) {
      return state.duration;
    }
    return position;
  }

  DBusObjectPath _trackObjectPath(NowPlayingState state) {
    final id = state.trackId;
    if (id == null) return _noTrackId;
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    return DBusObjectPath('/com/chen3feng/amplayer/track/t_$safe');
  }

  DBusDict _metadata(NowPlayingState state) {
    if (!state.hasTrack) return DBusDict.stringVariant({});
    final props = <String, DBusValue>{
      'mpris:trackid': _trackObjectPath(state),
      'xesam:title': DBusString(state.title),
      'xesam:artist': DBusArray(DBusSignature('s'), [
        if (state.artist.isNotEmpty) DBusString(state.artist),
      ]),
    };
    if (state.album.isNotEmpty) props['xesam:album'] = DBusString(state.album);
    if (state.duration > Duration.zero) {
      props['mpris:length'] = DBusInt64(state.duration.inMicroseconds);
    }
    final art = artworkUrl;
    if (art != null && art.isNotEmpty) {
      props['mpris:artUrl'] = DBusString(art);
    }
    return DBusDict.stringVariant(props);
  }

  bool _sameMetadata(NowPlayingState a, NowPlayingState b) =>
      a.hasTrack == b.hasTrack &&
      a.trackId == b.trackId &&
      a.title == b.title &&
      a.artist == b.artist &&
      a.album == b.album &&
      a.duration == b.duration;

  Map<String, DBusValue> _rootProperties() => {
    'CanQuit': DBusBoolean(false),
    'CanRaise': DBusBoolean(false),
    'HasTrackList': DBusBoolean(false),
    'Identity': DBusString('amplayer'),
    'DesktopEntry': DBusString('amplayer'),
    'SupportedUriSchemes': DBusArray(DBusSignature('s')),
    'SupportedMimeTypes': DBusArray(DBusSignature('s')),
  };

  Map<String, DBusValue> _playerProperties() => {
    'PlaybackStatus': DBusString(mprisPlaybackStatus(_state.status)),
    'LoopStatus': DBusString(mprisLoopStatus(_state.loopMode)),
    'Rate': DBusDouble(1.0),
    'Shuffle': DBusBoolean(_state.shuffle),
    'Metadata': _metadata(_state),
    'Volume': DBusDouble(_state.volume),
    'Position': DBusInt64(currentPosition().inMicroseconds),
    'MinimumRate': DBusDouble(1.0),
    'MaximumRate': DBusDouble(1.0),
    'CanGoNext': DBusBoolean(_state.canGoNext),
    'CanGoPrevious': DBusBoolean(_state.canGoPrevious),
    'CanPlay': DBusBoolean(_state.hasTrack || _state.canGoNext),
    'CanPause': DBusBoolean(_state.hasSource),
    'CanSeek': DBusBoolean(_state.canSeek),
    'CanControl': DBusBoolean(true),
  };

  /// Applies a new snapshot, emitting `PropertiesChanged` and `Seeked` signals
  /// only when the exposed state actually changed.
  Future<void> updateState(NowPlayingState state) async {
    final now = _clock();
    final previous = _state;
    final expected = _positionAt(previous, _stateAt, now);
    final sameTrack =
        previous.hasTrack &&
        state.hasTrack &&
        previous.trackId == state.trackId;
    final seeked =
        sameTrack &&
        state.hasSource &&
        (state.position - expected).abs() > _seekJumpThreshold;
    final metadataChanged = !_sameMetadata(previous, state);
    final statusChanged = previous.status != state.status;
    final loopChanged = previous.loopMode != state.loopMode;
    final shuffleChanged = previous.shuffle != state.shuffle;
    final volumeChanged = (previous.volume - state.volume).abs() > 0.0001;
    final canSeekChanged = previous.canSeek != state.canSeek;
    final canGoNextChanged = previous.canGoNext != state.canGoNext;
    final canGoPreviousChanged = previous.canGoPrevious != state.canGoPrevious;
    final sourceChanged = previous.hasSource != state.hasSource;
    final canPlayChanged =
        (previous.hasTrack || previous.canGoNext) !=
        (state.hasTrack || state.canGoNext);

    _state = state;
    _stateAt = now;

    final changed = <String, DBusValue>{};
    if (metadataChanged) changed['Metadata'] = _metadata(state);
    if (statusChanged) {
      changed['PlaybackStatus'] = DBusString(mprisPlaybackStatus(state.status));
    }
    if (loopChanged) {
      changed['LoopStatus'] = DBusString(mprisLoopStatus(state.loopMode));
    }
    if (shuffleChanged) changed['Shuffle'] = DBusBoolean(state.shuffle);
    if (volumeChanged) changed['Volume'] = DBusDouble(state.volume);
    if (canSeekChanged) changed['CanSeek'] = DBusBoolean(state.canSeek);
    if (canGoNextChanged) changed['CanGoNext'] = DBusBoolean(state.canGoNext);
    if (canGoPreviousChanged) {
      changed['CanGoPrevious'] = DBusBoolean(state.canGoPrevious);
    }
    if (sourceChanged) changed['CanPause'] = DBusBoolean(state.hasSource);
    if (canPlayChanged) {
      changed['CanPlay'] = DBusBoolean(state.hasTrack || state.canGoNext);
    }

    if (changed.isNotEmpty) {
      await emitPropertiesChanged(
        mprisPlayerInterface,
        changedProperties: changed,
      );
    }
    if (seeked) {
      await emitSignal(mprisPlayerInterface, 'Seeked', [
        DBusInt64(state.position.inMicroseconds),
      ]);
    }
  }

  Future<void> _dispatch(MediaCommand command) => onCommand(command);

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    final interface = methodCall.interface;
    if (interface == mprisRootInterface) {
      return _handleRootMethod(methodCall);
    }
    if (interface == mprisPlayerInterface) {
      return _handlePlayerMethod(methodCall);
    }
    return DBusMethodErrorResponse.unknownInterface();
  }

  DBusMethodResponse _handleRootMethod(DBusMethodCall methodCall) {
    switch (methodCall.name) {
      case 'Raise':
      case 'Quit':
        return DBusMethodErrorResponse.notSupported();
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
  }

  Future<DBusMethodResponse> _handlePlayerMethod(
    DBusMethodCall methodCall,
  ) async {
    switch (methodCall.name) {
      case 'Play':
        await _dispatch(const MediaCommand(MediaCommandType.play));
        return DBusMethodSuccessResponse();
      case 'Pause':
        await _dispatch(const MediaCommand(MediaCommandType.pause));
        return DBusMethodSuccessResponse();
      case 'PlayPause':
        await _dispatch(const MediaCommand(MediaCommandType.togglePlayPause));
        return DBusMethodSuccessResponse();
      case 'Next':
        await _dispatch(const MediaCommand(MediaCommandType.next));
        return DBusMethodSuccessResponse();
      case 'Previous':
        await _dispatch(const MediaCommand(MediaCommandType.previous));
        return DBusMethodSuccessResponse();
      case 'Stop':
        await _dispatch(const MediaCommand(MediaCommandType.stop));
        return DBusMethodSuccessResponse();
      case 'Seek':
        if (methodCall.signature != DBusSignature('x')) {
          return DBusMethodErrorResponse.invalidArgs();
        }
        if (!_state.hasSource) return DBusMethodSuccessResponse();
        final offset = Duration(microseconds: methodCall.values[0].asInt64());
        await _dispatch(
          MediaCommand.seek(_clampPosition(currentPosition() + offset)),
        );
        return DBusMethodSuccessResponse();
      case 'SetPosition':
        if (methodCall.signature != DBusSignature('ox')) {
          return DBusMethodErrorResponse.invalidArgs();
        }
        final trackId = methodCall.values[0].asObjectPath();
        final position = Duration(microseconds: methodCall.values[1].asInt64());
        if (!_state.hasTrack ||
            trackId.value != _trackObjectPath(_state).value) {
          // Per the MPRIS spec, SetPosition for a different track is ignored.
          return DBusMethodSuccessResponse();
        }
        await _dispatch(MediaCommand.seek(_clampPosition(position)));
        return DBusMethodSuccessResponse();
      case 'OpenUri':
        return DBusMethodErrorResponse.notSupported();
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
  }

  Duration _clampPosition(Duration position) {
    if (position < Duration.zero) return Duration.zero;
    if (_state.duration > Duration.zero && position > _state.duration) {
      return _state.duration;
    }
    return position;
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final properties = switch (interface) {
      mprisRootInterface => _rootProperties(),
      mprisPlayerInterface => _playerProperties(),
      _ => null,
    };
    if (properties == null) return DBusMethodErrorResponse.unknownInterface();
    final value = properties[name];
    if (value == null) return DBusMethodErrorResponse.unknownProperty();
    return DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async {
    return switch (interface) {
      mprisRootInterface => DBusGetAllPropertiesResponse(_rootProperties()),
      mprisPlayerInterface => DBusGetAllPropertiesResponse(_playerProperties()),
      _ => DBusMethodErrorResponse.unknownInterface(),
    };
  }

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    if (interface != mprisPlayerInterface) {
      return DBusMethodErrorResponse.unknownProperty();
    }
    switch (name) {
      case 'LoopStatus':
        if (value is! DBusString) return DBusMethodErrorResponse.invalidArgs();
        final mode = parseMprisLoopStatus(value.value);
        if (mode == null) {
          return DBusMethodErrorResponse.invalidArgs('Invalid LoopStatus');
        }
        if (_state.loopMode != mode) {
          await _dispatch(MediaCommand.setLoopStatus(mode));
        }
        return DBusMethodSuccessResponse();
      case 'Shuffle':
        if (value is! DBusBoolean) return DBusMethodErrorResponse.invalidArgs();
        if (_state.shuffle != value.value) {
          await _dispatch(MediaCommand.setShuffle(value.value));
        }
        return DBusMethodSuccessResponse();
      case 'Volume':
        if (value is! DBusDouble) return DBusMethodErrorResponse.invalidArgs();
        final volume = value.value.clamp(0.0, 1.0).toDouble();
        if ((_state.volume - volume).abs() > 0.0001) {
          await _dispatch(MediaCommand.setVolume(volume));
        }
        return DBusMethodSuccessResponse();
      case 'Rate':
        // Playback rate is fixed at 1.0; accept that value as a no-op.
        if (value is DBusDouble && value.value == 1.0) {
          return DBusMethodSuccessResponse();
        }
        return DBusMethodErrorResponse.notSupported();
      case 'PlaybackStatus':
      case 'Metadata':
      case 'Position':
      case 'MinimumRate':
      case 'MaximumRate':
      case 'CanGoNext':
      case 'CanGoPrevious':
      case 'CanPlay':
      case 'CanPause':
      case 'CanSeek':
      case 'CanControl':
        return DBusMethodErrorResponse.propertyReadOnly();
      default:
        return DBusMethodErrorResponse.unknownProperty();
    }
  }

  static DBusIntrospectProperty _property(
    String name,
    String signature, {
    bool writable = false,
  }) => DBusIntrospectProperty(
    name,
    DBusSignature(signature),
    access: writable ? DBusPropertyAccess.readwrite : DBusPropertyAccess.read,
  );

  static DBusIntrospectMethod _method(
    String name, {
    List<DBusIntrospectArgument> args = const [],
  }) => DBusIntrospectMethod(name, args: args);

  @override
  List<DBusIntrospectInterface> introspect() => [
    DBusIntrospectInterface(
      mprisRootInterface,
      methods: [_method('Raise'), _method('Quit')],
      properties: [
        _property('CanQuit', 'b'),
        _property('CanRaise', 'b'),
        _property('HasTrackList', 'b'),
        _property('Identity', 's'),
        _property('DesktopEntry', 's'),
        _property('SupportedUriSchemes', 'as'),
        _property('SupportedMimeTypes', 'as'),
      ],
    ),
    DBusIntrospectInterface(
      mprisPlayerInterface,
      methods: [
        _method('Next'),
        _method('Previous'),
        _method('Pause'),
        _method('PlayPause'),
        _method('Stop'),
        _method('Play'),
        _method(
          'Seek',
          args: [
            DBusIntrospectArgument(
              DBusSignature('x'),
              DBusArgumentDirection.in_,
              name: 'Offset',
            ),
          ],
        ),
        _method(
          'SetPosition',
          args: [
            DBusIntrospectArgument(
              DBusSignature('o'),
              DBusArgumentDirection.in_,
              name: 'TrackId',
            ),
            DBusIntrospectArgument(
              DBusSignature('x'),
              DBusArgumentDirection.in_,
              name: 'Position',
            ),
          ],
        ),
        _method(
          'OpenUri',
          args: [
            DBusIntrospectArgument(
              DBusSignature('s'),
              DBusArgumentDirection.in_,
              name: 'Uri',
            ),
          ],
        ),
      ],
      signals: [
        DBusIntrospectSignal(
          'Seeked',
          args: [
            DBusIntrospectArgument(
              DBusSignature('x'),
              DBusArgumentDirection.out,
              name: 'Position',
            ),
          ],
        ),
      ],
      properties: [
        _property('PlaybackStatus', 's'),
        _property('LoopStatus', 's', writable: true),
        _property('Rate', 'd', writable: true),
        _property('Shuffle', 'b', writable: true),
        _property('Metadata', 'a{sv}'),
        _property('Volume', 'd', writable: true),
        _property('Position', 'x'),
        _property('MinimumRate', 'd'),
        _property('MaximumRate', 'd'),
        _property('CanGoNext', 'b'),
        _property('CanGoPrevious', 'b'),
        _property('CanPlay', 'b'),
        _property('CanPause', 'b'),
        _property('CanSeek', 'b'),
        _property('CanControl', 'b'),
      ],
    ),
  ];
}

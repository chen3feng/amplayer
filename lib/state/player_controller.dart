import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show WidgetsBinding, WidgetsBindingObserver, AppLifecycleState;
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';
import '../services/output_devices.dart';
import '../services/radio_stream.dart';
import '../services/window_fit.dart';
import '../skin.dart';
import '../skin_loader.dart';
import '../utils/aiff.dart';
import '../utils/crossfade.dart';
import '../utils/eqf.dart';
import '../utils/format.dart';
import '../utils/gapless.dart';
import '../utils/history_store.dart';
import '../utils/icy.dart';
import '../utils/metadata.dart';
import '../utils/playlist_io.dart';
import '../utils/replaygain.dart';
import '../utils/stream_url.dart';
import 'spectrum_data.dart';
import 'track_notification.dart';
import 'visualizer_settings.dart';

enum LoopMode { off, all, one }

class EqPreset {
  final String name;
  final List<double> bands;
  final double preamp;
  const EqPreset(this.name, this.bands, this.preamp);

  Map<String, dynamic> toJson() => {
    'name': name,
    'bands': bands,
    'preamp': preamp,
  };

  static EqPreset? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final bandsRaw = json['bands'];
    final preamp = json['preamp'];
    if (name is! String ||
        name.trim().isEmpty ||
        bandsRaw is! List ||
        preamp is! num) {
      return null;
    }
    final bands = <double>[];
    for (final b in bandsRaw) {
      if (b is! num) return null;
      bands.add(b.toDouble().clamp(-20.0, 20.0).toDouble());
    }
    if (bands.length != 10) return null;
    return EqPreset(
      name.trim(),
      bands,
      preamp.toDouble().clamp(-20.0, 20.0).toDouble(),
    );
  }
}

const List<String> kEqBandLabels = [
  '60',
  '170',
  '310',
  '600',
  '1K',
  '3K',
  '6K',
  '12K',
  '14K',
  '16K',
];

const List<EqPreset> kEqPresets = [
  EqPreset('Flat', [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], 0.0),
  EqPreset('Rock', [5.0, 4.0, 3.0, 1.0, -1.0, -2.0, -1.0, 2.0, 3.0, 4.0], 0.0),
  EqPreset('Pop', [-1.0, 2.0, 4.0, 4.0, 2.0, 0.0, -1.0, -1.0, 2.0, 2.0], 0.0),
  EqPreset('Jazz', [4.0, 3.0, 1.0, 2.0, -2.0, -2.0, 0.0, 2.0, 3.0, 4.0], 0.0),
  EqPreset('Classical', [
    4.0,
    3.0,
    2.0,
    0.0,
    -1.0,
    -1.0,
    0.0,
    2.0,
    3.0,
    4.0,
  ], 0.0),
  EqPreset('Dance', [6.0, 5.0, 2.0, 0.0, 0.0, -3.0, -4.0, -4.0, 1.0, 2.0], 0.0),
  EqPreset('Bass Boost', [
    9.0,
    8.0,
    6.0,
    4.0,
    2.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
  ], 0.0),
  EqPreset('Treble', [0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 3.0, 5.0, 7.0, 8.0], 0.0),
  EqPreset('Vocal', [-2.0, -1.0, 0.0, 2.0, 4.0, 4.0, 3.0, 1.0, 0.0, -1.0], 0.0),
  EqPreset('Techno', [5.0, 4.0, 1.0, -2.0, -1.0, 2.0, 5.0, 5.0, 4.0, 5.0], 0.0),
  EqPreset('Full Bass', [
    8.0,
    7.0,
    6.0,
    5.0,
    3.0,
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
  ], 0.0),
  EqPreset('Full Treble', [
    -2.0,
    -1.0,
    0.0,
    1.0,
    3.0,
    5.0,
    7.0,
    8.0,
    9.0,
    9.0,
  ], 0.0),
  EqPreset('Loudness', [
    6.0,
    5.0,
    0.0,
    -1.0,
    -2.0,
    -1.0,
    2.0,
    5.0,
    7.0,
    8.0,
  ], 0.0),
];

/// Owns playback state, playlist, equalizer settings and persistence.
///
/// Audio is rendered by [SoLoud]: the equalizer is a real 10-band parametric
/// filter on the global chain and the spectrum visualizer consumes real FFT
/// data from the mixer output.
class PlayerController extends ChangeNotifier with WidgetsBindingObserver {
  /// [bindAudio] is false only in widget tests / previews where the native
  /// audio plugin is unavailable. [outputDeviceBackend] can be injected in
  /// tests to simulate playback devices without a real audio engine.
  PlayerController(
    this._prefs, {
    bool bindAudio = true,
    OutputDeviceBackend? outputDeviceBackend,
    List<SkinTheme> bundledSkins = const [],
  }) {
    this.bundledSkins.addAll(bundledSkins);
    outputDevices = OutputDeviceManager(
      _prefs,
      outputDeviceBackend ??
          (bindAudio
              ? const SoLoudOutputDeviceBackend()
              : const NoopOutputDeviceBackend()),
    )..addListener(_onOutputDevicesChanged);
    _load();
    if (bindAudio) _bind();
  }

  final SharedPreferences _prefs;

  /// Output-device selection, persistence and hot-switch fallback.
  late final OutputDeviceManager outputDevices;

  bool _observingLifecycle = false;
  bool _appResumed = true;

  /// Active built-in colour scheme; persisted across launches.
  AppTheme theme = AppTheme.original;

  /// Visualizer rendering mode and style; persisted across launches.
  VisualizerMode visualizerMode = VisualizerMode.bars;
  VisualizerStyle visualizerStyle = VisualizerStyle.classic;

  /// Whether the transient track-change notifier is shown; persisted.
  bool trackNotifierEnabled = true;

  /// Active track-change notice, or null when nothing is being shown.
  TrackNotification? trackNotice;

  int _noticeSequence = 0;
  String? _lastAnnouncedTrackKey;

  /// Key of the active skin: a built-in name, `json:<id>` for a bundled JSON
  /// skin, or `wsz:<path>` for a classic `.wsz` skin loaded by the user.
  String activeSkinKey = 'original';

  /// Bundled JSON skins loaded from `assets/skins/`.
  final List<SkinTheme> bundledSkins = [];

  /// Classic `.wsz` skin loaded by the user, if any.
  SkinTheme? wszSkin;

  final List<Track> playlist = [];
  int currentIndex = -1;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  double volume = 0.8;

  /// Stereo balance: -1 = full left, 0 = center, +1 = full right.
  double balance = 0.0;
  bool muted = false;
  bool shuffle = false;
  bool crossfade = false;

  /// Crossfade length in seconds (persisted); used while [crossfade] is on.
  int crossfadeSeconds = 3;
  LoopMode repeat = LoopMode.off;

  /// Crossfade duration derived from [crossfadeSeconds].
  Duration get crossfadeDuration => Duration(seconds: crossfadeSeconds);

  /// When true successive tracks are preloaded and scheduled sample-accurately
  /// on the engine clock, and MP3 encoder delay/padding is trimmed.
  bool gapless = true;

  /// ReplayGain loudness compensation mode; persisted across launches.
  ReplayGainMode replayGainMode = ReplayGainMode.off;

  /// When true the main timer shows the remaining time instead of elapsed.
  bool timeRemaining = false;

  /// When true playback stops at the end of the current track instead of
  /// advancing to the next one. Transient (not persisted).
  bool stopAfterCurrent = false;

  /// True while a fade-out stop is in progress.
  bool fadingOut = false;

  bool showEq = true;
  bool showPlaylist = true;

  /// Desktop window zoom (1x–3x, half steps); persisted, ignored on Android.
  double zoom = 1.0;

  /// Whether the desktop window stays above other windows; persisted.
  bool alwaysOnTop = false;

  /// Windowshade state for each panel (collapsed to its title bar); persisted.
  bool shadeMain = false;
  bool shadeEq = false;
  bool shadePlaylist = false;

  /// When true desktop builds register system-wide transport hotkeys.
  /// Persisted across launches.
  bool globalHotkeysEnabled = true;

  bool eqEnabled = true;
  bool eqAuto = false;
  double preamp = 0;
  List<double> eqBands = List<double>.filled(10, 0);
  String eqPresetName = 'Flat';

  /// User-saved equalizer presets, persisted in SharedPreferences.
  final List<EqPreset> userPresets = [];

  String playlistName = 'PLAYLIST 001';
  String filter = '';
  final Set<int> selected = {};
  String? lastError;

  /// Recently played tracks, newest first (capped, persisted).
  final List<HistoryEntry> history = [];

  /// Bookmarked tracks, newest first (persisted).
  final List<BookmarkEntry> bookmarks = [];

  /// Real-time spectrum data fed by the audio engine's FFT output.
  final SpectrumData spectrum = SpectrumData(barCount: 28);

  // --- Internet radio state --------------------------------------------------
  /// Connection/playback state of the current stream track.
  RadioState radioState = RadioState.idle;

  /// Human-readable status while connecting, buffering or reconnecting.
  String? radioStatusMessage;

  /// Latest ICY now-playing metadata for the current stream (ephemeral; not
  /// written into the playlist entry so the station keeps its own title).
  IcyMetadata? streamMetadata;

  RadioStreamSession? _radioSession;
  Stopwatch? _radioStopwatch;
  bool _radioPausedByUser = false;
  bool _radioReadingPaused = false;

  static const int _radioMaxBufferBytes = 32 * 1024 * 1024;
  // Keep at least bufferingTimeNeeds (2s) of decoded audio buffered before
  // resuming network reads so backpressure never causes a playback underrun.
  static const int _radioHighWaterBytes = 3 * 1024 * 1024;
  static const int _radioLowWaterBytes = 1536 * 1024;

  // --- Audio engine state ----------------------------------------------------
  SoLoud get _soloud => SoLoud.instance;
  bool _engineReady = false;
  bool _audioBound = false;
  Future<bool>? _initFuture;
  AudioSource? _source;
  SoundHandle? _handle;

  /// Every voice started by this controller that may still be playing.
  /// Normally at most one, but tracking them all lets a track switch stop a
  /// voice even if its handle was lost to a concurrent load.
  final Set<SoundHandle> _liveHandles = {};

  /// Monotonic id of the latest [playIndex] request. Async loads compare
  /// against it so a slow, superseded load never starts a second voice.
  int _playToken = 0;

  /// Serializes voice teardown so a new track waits for the previous stop.
  Future<void> _stopChain = Future<void>.value();

  /// Cancels an in-flight platform decode when the track is superseded.
  AudioCancelToken? _decodeCancel;
  Timer? _posTimer;
  StreamSubscription<StreamSoundEvent>? _soundSub;
  AudioData? _audioData;
  Timer? _visTimer;
  bool _visInit = false;
  bool _disposed = false;

  bool _completed = false;
  bool _hasSource = false;
  Timer? _errorTimer;

  /// Multiplier applied on top of the controller volume while fading out.
  /// Never persisted and never shown in the UI.
  double _fadeGain = 1.0;
  Timer? _fadeTimer;
  int _fadeToken = 0;

  // --- Gapless playback state ----------------------------------------------
  /// The next track's preloaded source (and, when scheduled, its pending
  /// voice handle).
  _PendingNext? _pendingNext;

  /// Monotonic id of the latest gapless arm/cancel request.
  int _pendingGen = 0;

  /// Content window of the currently active voice (delay/padding trimmed).
  Duration _trimStart = Duration.zero;
  Duration _trimEnd = Duration.zero;
  Duration _contentDuration = Duration.zero;

  /// Amount subtracted from SoLoud's raw voice position to get the displayed
  /// content position.
  Duration _positionOffset = Duration.zero;

  /// Engine time at which the active voice's content (position zero) began
  /// playing in the current uninterrupted run. Null while paused/stopped.
  Duration? _activeStartAt;

  /// Whether the active voice has an engine-clock stop scheduled (trimming its
  /// padding and/or ending it exactly at a scheduled hand-off).
  bool _currentStopScheduled = false;

  /// True while the outgoing voice of a scheduled crossfade is fading out
  /// (its voice volume has been handed to the engine's fader).
  bool _crossfadeActive = false;

  static const Duration _farFuture = Duration(days: 3650);

  bool get hasSource => _hasSource;

  /// Whether a next track is currently preloaded or scheduled.
  @visibleForTesting
  bool get hasPendingGapless => _pendingNext != null;

  /// Whether the pending next track is scheduled as a crossfade.
  @visibleForTesting
  bool get hasPendingCrossfade => _pendingNext?.crossfade ?? false;

  /// Text shown on the main seven-segment timer.
  String get timeDisplayText =>
      timeRemaining ? fmtRemaining(position, duration) : fmtDuration(position);

  Track? get currentTrack =>
      (currentIndex >= 0 && currentIndex < playlist.length)
      ? playlist[currentIndex]
      : null;

  /// Whether the current track is an internet radio stream.
  bool get isStreamTrack => currentTrack?.isStream ?? false;

  /// Now-playing title for the main display and window title. For streams
  /// this prefers the latest ICY `StreamTitle` ("Artist - Title").
  String? get nowPlayingTitle {
    final t = currentTrack;
    if (t == null) return null;
    if (t.isStream) {
      final meta = streamMetadata;
      if (meta != null && !meta.isEmpty) return meta.displayTitle;
    }
    return t.displayTitle;
  }

  /// Now-playing artist for the platform media session. Uses ICY metadata for
  /// streams when available.
  String? get nowPlayingArtist {
    final t = currentTrack;
    if (t == null) return null;
    if (t.isStream) {
      final meta = streamMetadata;
      if (meta != null && meta.artist.isNotEmpty) return meta.artist;
    }
    return t.artist.isEmpty ? null : t.artist;
  }

  /// Status line shown while a stream is connecting, buffering or
  /// reconnecting; null when nothing special needs to be shown.
  String? get radioStatusText {
    final t = currentTrack;
    if (t == null || !t.isStream) return null;
    switch (radioState) {
      case RadioState.connecting:
        return 'Connecting...';
      case RadioState.buffering:
        return 'Buffering...';
      case RadioState.reconnecting:
        return radioStatusMessage ?? 'Reconnecting...';
      case RadioState.error:
        return radioStatusMessage ?? 'Stream error';
      case RadioState.playing:
      case RadioState.idle:
        return null;
    }
  }

  /// Playback state: playing, paused (a source is loaded but not playing) or
  /// stopped (no source loaded).
  PlaybackStatus get playbackStatus {
    if (playing) return PlaybackStatus.playing;
    if (_hasSource) return PlaybackStatus.paused;
    return PlaybackStatus.stopped;
  }

  String get infoLine {
    final t = currentTrack;
    if (t == null) return '---KBPS  STEREO  --.-KHZ';
    if (t.isStream) {
      final br = t.bitrate;
      return br != null ? '${br}KBPS  STREAM' : 'STREAM';
    }
    final br = t.bitrate ?? (t.isAsset ? 352 : 128);
    final sr = t.sampleRate ?? (t.isAsset ? 22050 : 44100);
    final ch = t.channels ?? (t.isAsset ? 1 : 2);
    final khz = ((sr / 100.0).floor() / 10).toStringAsFixed(1);
    return '${br}KBPS  ${ch == 1 ? 'MONO' : 'STEREO'}  ${khz}KHZ';
  }

  // ---------------------------------------------------------------------------
  // Persistence / audio bindings
  // ---------------------------------------------------------------------------

  void _load() {
    try {
      final raw = _prefs.getString('playlist');
      if (raw != null) {
        final list = jsonDecode(raw) as List<dynamic>;
        for (final e in list) {
          playlist.add(Track.fromJson(e as Map<String, dynamic>));
        }
      }
    } catch (_) {
      // Corrupt playlist data: fall back to the demo track.
    }
    if (playlist.isEmpty) playlist.add(Track.demo());

    currentIndex = (_prefs.getInt('currentIndex') ?? 0).clamp(
      0,
      playlist.length - 1,
    );
    volume = (_prefs.getDouble('volume') ?? 0.8).clamp(0.0, 1.0);
    balance = (_prefs.getDouble('balance') ?? 0.0).clamp(-1.0, 1.0);
    muted = _prefs.getBool('muted') ?? false;
    shuffle = _prefs.getBool('shuffle') ?? false;
    gapless = _prefs.getBool('gapless') ?? true;
    crossfade = _prefs.getBool('crossfade') ?? false;
    crossfadeSeconds = (_prefs.getInt('crossfadeSeconds') ?? 3).clamp(1, 10);
    repeat =
        LoopMode.values[(_prefs.getInt('repeat') ?? 0).clamp(
          0,
          LoopMode.values.length - 1,
        )];
    final rgName = _prefs.getString('replayGainMode');
    replayGainMode = ReplayGainMode.values.firstWhere(
      (m) => m.name == rgName,
      orElse: () => ReplayGainMode.off,
    );
    timeRemaining = _prefs.getBool('timeRemaining') ?? false;
    eqEnabled = _prefs.getBool('eqEnabled') ?? true;
    eqAuto = _prefs.getBool('eqAuto') ?? false;
    preamp = _prefs.getDouble('preamp') ?? 0;
    final bandsRaw = _prefs.getString('eqBands');
    if (bandsRaw != null) {
      try {
        final l = (jsonDecode(bandsRaw) as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList();
        if (l.length == 10) eqBands = l;
      } catch (_) {}
    }
    eqPresetName = _prefs.getString('eqPreset') ?? 'Flat';
    final userPresetsRaw = _prefs.getString('eqUserPresets');
    if (userPresetsRaw != null) {
      try {
        final list = jsonDecode(userPresetsRaw) as List<dynamic>;
        for (final e in list) {
          final preset = EqPreset.fromJson(e);
          if (preset != null) userPresets.add(preset);
        }
      } catch (_) {}
    }
    showEq = _prefs.getBool('showEq') ?? true;
    showPlaylist = _prefs.getBool('showPlaylist') ?? true;
    zoom = normalizeZoom(_prefs.getDouble('zoom') ?? 1.0);
    alwaysOnTop = _prefs.getBool('alwaysOnTop') ?? false;
    shadeMain = _prefs.getBool('shadeMain') ?? false;
    shadeEq = _prefs.getBool('shadeEq') ?? false;
    shadePlaylist = _prefs.getBool('shadePlaylist') ?? false;
    globalHotkeysEnabled = _prefs.getBool('globalHotkeysEnabled') ?? true;
    _loadSkinSelection();
    final vizMode = _prefs.getString('visualizerMode');
    visualizerMode = VisualizerMode.values.firstWhere(
      (m) => m.name == vizMode,
      orElse: () => VisualizerMode.bars,
    );
    final vizStyle = _prefs.getString('visualizerStyle');
    visualizerStyle = VisualizerStyle.values.firstWhere(
      (s) => s.name == vizStyle,
      orElse: () => VisualizerStyle.classic,
    );
    trackNotifierEnabled = _prefs.getBool('trackNotifier') ?? true;
    playlistName = _prefs.getString('playlistName') ?? 'PLAYLIST 001';
    history.addAll(
      HistoryStore.decodeHistory(
        _prefs.getString(HistoryStore.historyPrefsKey),
      ),
    );
    bookmarks.addAll(
      HistoryStore.decodeBookmarks(
        _prefs.getString(HistoryStore.bookmarksPrefsKey),
      ),
    );
    if (currentIndex >= 0) selected.add(currentIndex);
    duration = currentTrack?.duration ?? Duration.zero;
  }

  void _bind() {
    _audioBound = true;
    if (!_observingLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }
    unawaited(_ensureEngine());
    // Fill in durations for entries imported before the stream probe could
    // read them (or while the file was unavailable).
    final missing = [
      for (final t in playlist)
        if (!t.isAsset && !t.isStream && t.duration == null) t,
    ];
    if (missing.isNotEmpty) unawaited(_probeMetadata(missing));
  }

  Future<bool> _ensureEngine() {
    if (_engineReady) return Future.value(true);
    return _initFuture ??= _doInit();
  }

  Future<bool> _doInit() async {
    try {
      if (!_soloud.isInitialized) {
        // The backend initializes with a 1024-sample buffer for the FFT
        // visualizer and applies the persisted output-device preference.
        await outputDevices.initializeEngine();
      } else {
        outputDevices.refreshDevices();
      }
      _engineReady = true;
      outputDevices.startMonitoring(
        isActive: () => !_disposed && (playing || _appResumed),
      );
      _applyVolume();
      _applyEq();
      _initVisualization();
      return true;
    } catch (e) {
      debugPrint('Audio init error: $e');
      _initFuture = null;
      _engineReady = false;
      return false;
    }
  }

  void _initVisualization() {
    if (_visInit || !_engineReady) return;
    try {
      _soloud.setVisualizationEnabled(true);
      _soloud.setFftSmoothing(0.35);
      _audioData = AudioData(GetSamplesKind.linear);
      _visInit = true;
      // Poll the mixer's FFT/wave texture at ~30 Hz while playing. The
      // visualizer widget reads [spectrum] on its own ticker, so this does
      // not rebuild the UI.
      _visTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
        if (!_engineReady || _disposed || !playing) return;
        final data = _audioData;
        if (data == null) return;
        try {
          data.updateSamples();
          final samples = data.getAudioData(alwaysReturnData: false);
          if (samples.length >= 512) {
            // First 256 floats are FFT magnitudes, the next 256 the waveform.
            final fft = Float32List.sublistView(samples, 0, 256);
            final wave = Float32List.sublistView(samples, 256, 512);
            spectrum.updateFromFft(fft, waveform: wave);
          }
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('Visualization error: $e');
    }
  }

  /// Pushes volume + preamp gain to the mixer.
  void _applyVolume() {
    if (!_engineReady) return;
    try {
      _soloud.setGlobalVolume(engineGain);
    } catch (e) {
      debugPrint('Volume error: $e');
    }
  }

  /// Global engine volume: [volume] times preamp, fadeout ramp and the
  /// current track's ReplayGain multiplier, capped at 1.0.
  ///
  /// Exposed for tests; none of these multipliers change the persisted/displayed
  /// [volume].
  @visibleForTesting
  double get engineGain {
    final preampGain = pow(10, preamp / 20).toDouble();
    final replayGain = replayGainMultiplierForTrack(
      currentTrack,
      replayGainMode,
    );
    return muted
        ? 0.0
        : (volume * preampGain * _fadeGain * replayGain)
              .clamp(0.0, 1.0)
              .toDouble();
  }

  /// Applies left/right balance to the active voice and any scheduled
  /// next-track voice.
  void _applyBalance() {
    if (!_engineReady || !_soloud.isInitialized) return;
    final handles = <SoundHandle>{?_handle, ?_pendingNext?.handle};
    if (handles.isEmpty) return;
    final pan = balance.clamp(-1.0, 1.0).toDouble();
    for (final h in handles) {
      try {
        if (_soloud.getIsValidVoiceHandle(h)) {
          _soloud.setPan(h, pan);
        }
      } catch (e) {
        debugPrint('Balance error: $e');
      }
    }
  }

  /// Applies the 10-band parametric EQ to the global filter chain.
  ///
  /// SoLoud's parametric EQ spaces its bands logarithmically from 30 Hz to
  /// 16 kHz; each band gain is a linear multiplier (1.0 = 0 dB, 0..4).
  void _applyEq() {
    if (!_engineReady) return;
    try {
      final eq = _soloud.filters.parametricEqFilter;
      if (!eqEnabled) {
        if (eq.isActive) eq.deactivate();
        return;
      }
      if (!eq.isActive) {
        eq.activate();
        eq.wet.value = 1.0;
        eq.numBands.value = eqBands.length.toDouble();
      }
      for (var i = 0; i < eqBands.length; i++) {
        final linear = pow(10, eqBands[i] / 20).toDouble().clamp(0.0, 4.0);
        eq.bandGain(i).value = linear;
      }
    } catch (e) {
      debugPrint('EQ error: $e');
    }
  }

  Future<void> _stopVoice() {
    final run = _stopChain.then((_) => _doStopVoice());
    _stopChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Extensions SoLoud decodes natively (MP3, WAV, OGG Vorbis/Opus, FLAC).
  static const Set<String> _soloudExtensions = {
    'mp3',
    'wav',
    'wave',
    'ogg',
    'oga',
    'opus',
    'flac',
  };

  /// AIFF/AIFC are decoded by the pure-Dart decoder in `utils/aiff.dart`.
  static const Set<String> _aiffExtensions = {'aif', 'aiff', 'aifc'};

  static String _extOf(String path) =>
      p.extension(path).toLowerCase().replaceFirst('.', '');

  /// Whether [path] is an AIFF/AIFC file handled by the pure-Dart decoder.
  static bool isAiff(String path) => _aiffExtensions.contains(_extOf(path));

  /// Whether a track must be decoded through the platform codec first.
  ///
  /// SoLoud has no AAC/ALAC/MPEG Layer I/II decoder, so M4A/M4B, AAC, ALAC,
  /// WMA, MP1 and MP2 are converted to WAV before playback. AIFF/AIFC are
  /// decoded in Dart by [decodeAiffFileToWav], not by the platform codec.
  static bool needsPlatformDecode(String path) {
    final ext = _extOf(path);
    return ext.isNotEmpty &&
        !_soloudExtensions.contains(ext) &&
        !_aiffExtensions.contains(ext);
  }

  /// Input format hint for the platform decoder.
  ///
  /// M4B audiobooks use the same MP4/AAC container as M4A, and AIFC is the
  /// AIFF container family, so map them to the hints platform decoders and
  /// temporary input extensions recognize.
  static String decoderFormatHint(String path) {
    final ext = _extOf(path);
    switch (ext) {
      case 'm4b':
        return 'm4a';
      case 'aifc':
        return 'aiff';
      default:
        return ext;
    }
  }

  /// Whether a track must be pre-decoded to WAV before SoLoud can play it,
  /// either by the pure-Dart AIFF decoder or by the platform decoder.
  static bool needsPredecode(String path) =>
      needsPlatformDecode(path) || isAiff(path);

  void _throwIfDecodeCancelled(AudioCancelToken token) {
    if (token.isCancelled) {
      throw const AudioDecoderException(
        'Cancelled',
        code: AudioDecoderException.cancelledCode,
      );
    }
  }

  /// Loads a file for SoLoud, converting formats it cannot decode itself
  /// (M4A/M4B/AAC/ALAC, WMA, MP1/MP2, ...) to WAV with the platform decoder.
  ///
  /// AIFF/AIFC files are decoded first by the pure-Dart decoder so they play
  /// on every platform; unsupported AIFC compression types fall back to the
  /// platform decoder.
  Future<AudioSource> _loadFileSource(
    Track track, {
    AudioCancelToken? cancelToken,
  }) async {
    final ext = _extOf(track.path);
    if (_aiffExtensions.contains(ext)) {
      final token = cancelToken ?? AudioCancelToken();
      if (cancelToken == null) _decodeCancel = token;
      try {
        _throwIfDecodeCancelled(token);
        Uint8List? wav;
        try {
          wav = await decodeAiffFileToWav(track.path);
        } on AiffUnsupportedException catch (e) {
          // Valid AIFF/AIFC with a compression type the Dart decoder does not
          // implement (e.g. IMA ADPCM): try the platform decoder instead.
          debugPrint(
            'AIFF Dart decode unsupported ($e); trying platform decoder',
          );
        }
        _throwIfDecodeCancelled(token);
        if (wav != null) {
          return await _soloud.loadMem(track.path, wav, mode: LoadMode.memory);
        }
        final bytes = await File(track.path).readAsBytes();
        final converted = await AudioDecoder.convertToBytes(
          bytes,
          // AVFoundation and other platform decoders know `.aiff`; AIFC is
          // the same container family, so use that extension for the temp
          // input file.
          formatHint: decoderFormatHint(track.path),
          format: AudioFormat.wav,
          options: const WavOptions(bitDepth: 16),
          cancelToken: token,
        );
        return await _soloud.loadMem(
          track.path,
          converted,
          mode: LoadMode.memory,
        );
      } finally {
        if (cancelToken == null && identical(_decodeCancel, token)) {
          _decodeCancel = null;
        }
      }
    }
    if (!needsPlatformDecode(track.path)) {
      // Memory mode decodes the whole stream up front to avoid start/seek
      // latency and gaps.
      return _soloud.loadFile(track.path, mode: LoadMode.memory);
    }
    final token = cancelToken ?? AudioCancelToken();
    if (cancelToken == null) _decodeCancel = token;
    try {
      final bytes = await File(track.path).readAsBytes();
      final wav = await AudioDecoder.convertToBytes(
        bytes,
        formatHint: decoderFormatHint(track.path),
        format: AudioFormat.wav,
        options: const WavOptions(bitDepth: 16),
        cancelToken: token,
      );
      return await _soloud.loadMem(track.path, wav, mode: LoadMode.memory);
    } finally {
      if (cancelToken == null && identical(_decodeCancel, token)) {
        _decodeCancel = null;
      }
    }
  }

  Future<void> _doStopVoice() async {
    _stopPosTimer();
    _cancelPendingNext();
    _crossfadeActive = false;
    _soundSub?.cancel();
    _soundSub = null;
    _decodeCancel?.cancel();
    _decodeCancel = null;
    _radioSession?.dispose();
    _radioSession = null;
    _radioStopwatch?.stop();
    _radioStopwatch = null;
    _radioPausedByUser = false;
    _radioReadingPaused = false;
    _resetGaplessCurrentState();
    final h = _handle;
    _handle = null;
    final s = _source;
    _source = null;
    if (!_engineReady || !_soloud.isInitialized) {
      _liveHandles.clear();
      return;
    }
    // Stop every voice we started, not just the latest handle, so switching
    // tracks can never leave an earlier song playing under the new one.
    final handles = <SoundHandle>{..._liveHandles, ?h};
    _liveHandles.clear();
    for (final handle in handles) {
      try {
        if (_soloud.getIsValidVoiceHandle(handle)) {
          await _soloud.stop(handle);
        }
      } catch (_) {}
    }
    if (s != null && _soloud.isValidAudioSource(s)) {
      try {
        await _soloud.disposeSource(s);
      } catch (_) {}
    }
    // Keep any handle that is somehow still alive so the next switch retries.
    for (final handle in handles) {
      try {
        if (_soloud.getIsValidVoiceHandle(handle)) _liveHandles.add(handle);
      } catch (_) {}
    }
  }

  void _startPosTimer() {
    _posTimer?.cancel();
    _posTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!_engineReady || _disposed) return;
      final current = currentTrack;
      if (current != null && current.isStream) {
        final sw = _radioStopwatch;
        if (sw != null && sw.isRunning) {
          final p = sw.elapsed;
          if (p != position) {
            position = p;
            notifyListeners();
          }
        }
        _updateRadioReading();
        return;
      }
      // Fallback hand-off in case the queue's end event is delayed: once the
      // engine clock reaches the hand-off point, the next voice is active.
      // For a crossfade the next voice starts earlier (scheduledAt) but the
      // hand-off only happens when the outgoing voice ends (commitAt).
      final pending = _pendingNext;
      if (pending != null &&
          pending.handle != null &&
          pending.scheduledAt != null &&
          !pending.cancelled) {
        try {
          final ph = pending.handle!;
          final commitAt = pending.commitAt ?? pending.scheduledAt!;
          if (_soloud.getIsValidVoiceHandle(ph) &&
              _soloud.getEngineTime() >= commitAt) {
            _commitPendingNext(pending);
            return;
          }
        } catch (_) {}
      }
      final h = _handle;
      if (h == null) return;
      try {
        if (!_soloud.getIsValidVoiceHandle(h)) return;
        final p = positionFromRaw(
          _soloud.getPosition(h),
          _positionOffset,
          _contentDuration,
        );
        if (p != position) {
          position = p;
          notifyListeners();
        }
      } catch (_) {}
    });
  }

  void _stopPosTimer() {
    _posTimer?.cancel();
    _posTimer = null;
  }

  // ---------------------------------------------------------------------------
  // Gapless playback
  // ---------------------------------------------------------------------------

  /// The index of the track that should be preloaded next, or `null` when
  /// neither gapless hand-off nor crossfade applies (disabled, stopped, last
  /// track with repeat off, repeat-one loop, stop-after-current...).
  ///
  /// Crossfade works even when [gapless] is off; when [crossfade] is off the
  /// gapless behavior is unchanged. Repeat-one intentionally uses the normal
  /// completion path (restarting the track), as does a single-entry playlist
  /// wrapping onto itself.
  @visibleForTesting
  int? planGaplessNextIndex() {
    if ((!gapless && !crossfade) ||
        stopAfterCurrent ||
        fadingOut ||
        !playing ||
        !_hasSource ||
        _completed) {
      return null;
    }
    if (repeat == LoopMode.one) return null;
    final current = currentTrack;
    if (current != null && current.isStream) return null;
    final next = _nextIndex(auto: true);
    if (next == null || next == currentIndex) return null;
    if (next < 0 || next >= playlist.length) return null;
    if (playlist[next].isStream) return null;
    return next;
  }

  /// Arms gapless preloading/scheduling for the next track.
  ///
  /// Any previously armed pending track is cancelled first, so calling this
  /// again after a seek, resume, repeat/shuffle change or playlist edit
  /// re-evaluates the new next track.
  Future<void> _armGapless() async {
    _cancelPendingNext();
    if (!_audioBound || _disposed || !_engineReady || !_soloud.isInitialized) {
      return;
    }
    final nextIdx = planGaplessNextIndex();
    if (nextIdx == null) return;
    final currentHandle = _handle;
    if (currentHandle == null) return;
    final token = _playToken;
    final track = playlist[nextIdx];
    if (track == currentTrack) return;

    final gen = _pendingGen;
    final p = _PendingNext(track: track);
    _pendingNext = p;

    AudioSource? loaded;
    final needsDecode = !track.isAsset && needsPredecode(track.path);
    final decodeToken = needsDecode ? AudioCancelToken() : null;
    p.cancelToken = decodeToken;
    try {
      if (track.isAsset) {
        loaded = await _soloud.loadAsset(track.path, mode: LoadMode.memory);
      } else {
        loaded = await _loadFileSource(track, cancelToken: decodeToken);
      }
    } catch (e) {
      debugPrint('Gapless preload error: $e');
      decodeToken?.cancel();
      if (_isPendingLive(p, gen, token)) {
        _discardPending(p);
      }
      return;
    }
    if (!_isPendingLive(p, gen, token) ||
        _disposed ||
        !playlist.contains(track) ||
        currentTrack == track) {
      await _disposeSourceIfNotCurrent(loaded);
      return;
    }
    p.source = loaded;

    Duration rawLen;
    try {
      rawLen = _soloud.getLength(loaded);
    } catch (_) {
      rawLen = Duration.zero;
    }
    final effectiveLen = rawLen > Duration.zero
        ? rawLen
        : (track.duration ?? Duration.zero);
    // Only trim when the engine reported the raw stream length; a Track's
    // cached duration may already have been trimmed by metadata probing.
    // LAME-tagged MP3s are already trimmed by flutter_soloud's dr_mp3 decoder.
    final trim = rawLen > Duration.zero
        ? playbackTrimForLength(track.gapless, rawLen)
        : GaplessTrim.none(effectiveLen);
    p.trimStart = trim.trimStart;
    p.trimEnd = trim.trimEnd;
    p.contentDuration = trim.content;

    final Duration now;
    final Duration contentEnd;
    try {
      now = _soloud.getEngineTime();
      final startAt = _activeStartAt;
      Duration? b;
      if (startAt != null) {
        // The engine-clock end of the active content window. This is exact
        // for a voice that was itself started via playScheduled, because its
        // start time is known on the engine clock.
        final end = startAt + _contentDuration;
        final remaining = end - now;
        if (remaining > Duration.zero &&
            remaining >= const Duration(milliseconds: 60)) {
          b = end;
        }
      } else {
        final rawPos = _soloud.getPosition(currentHandle);
        final elapsed = positionFromRaw(
          rawPos,
          _positionOffset,
          _contentDuration,
        );
        b = scheduledBoundary(
          engineNow: now,
          elapsed: elapsed,
          contentDuration: _contentDuration,
        );
      }
      if (b == null) {
        // Too close to the end (or timing unknown): keep the loaded source as
        // an event-driven fallback so it still starts without a decode pause.
        return;
      }
      contentEnd = b;
    } catch (e) {
      debugPrint('Gapless timing error: $e');
      return;
    }

    // Crossfade starts the next voice early and ramps both voices; gapless
    // starts the next voice exactly at the content end.
    final useCrossfade = crossfade;
    var nextStartAt = contentEnd;
    Duration? commitAt;
    var fadeDuration = Duration.zero;
    if (useCrossfade) {
      final schedule = planCrossfade(
        engineNow: now,
        contentEnd: contentEnd,
        fadeDuration: crossfadeDuration,
      );
      if (schedule == null) {
        // Too close to the end for a fade: keep the loaded source as the
        // event-driven fallback so it still starts without a decode pause.
        return;
      }
      nextStartAt = schedule.nextStartAt;
      commitAt = schedule.commitAt;
      fadeDuration = schedule.fadeDuration;
    }

    final source = loaded;
    final sub = source.soundEvents.listen(
      (e) => _onSoundEvent(source, e, token),
    );
    SoundHandle? nextHandle;
    var outgoingFadeScheduled = false;
    try {
      nextHandle = _soloud.playScheduled(
        source,
        nextStartAt,
        pan: balance.clamp(-1.0, 1.0).toDouble(),
        volume: useCrossfade ? 0.0 : 1.0,
      );
      if (nextHandle.isError || !_soloud.getIsValidVoiceHandle(nextHandle)) {
        throw StateError('playScheduled returned an invalid handle');
      }
      if (trim.trimStart > Duration.zero) {
        // Seek the still-waiting scheduled voice so it starts at the first
        // audible sample once the scheduled delay elapses.
        _soloud.seek(nextHandle, trim.trimStart);
      }
      if (trim.trimEnd > Duration.zero && trim.content > Duration.zero) {
        _soloud.stopScheduled(nextHandle, nextStartAt + trim.content);
        p.stopScheduled = true;
      }
      if (useCrossfade) {
        // Incoming fades 0 → 1; outgoing fades 1 → 0 and stops exactly when
        // its content window ends.
        _soloud.fadeScheduled(nextHandle, nextStartAt, 1.0, fadeDuration);
        _soloud.fadeScheduled(currentHandle, nextStartAt, 0.0, fadeDuration);
        outgoingFadeScheduled = true;
        _soloud.stopScheduled(currentHandle, commitAt!);
        _currentStopScheduled = true;
        _crossfadeActive = true;
      } else {
        // Schedule the cut of the current voice last: if any earlier native
        // call failed, the current track continues to its natural end and the
        // catch below can fall back cleanly.
        _soloud.stopScheduled(currentHandle, contentEnd);
        _currentStopScheduled = true;
      }
    } catch (e) {
      debugPrint('Gapless scheduling error: $e');
      p.stopScheduled = false;
      if (outgoingFadeScheduled) {
        // Cancel the outgoing fade and restore its full voice volume.
        try {
          if (_soloud.getIsValidVoiceHandle(currentHandle)) {
            _soloud.setVolume(currentHandle, 1.0);
          }
        } catch (_) {}
      }
      try {
        await sub.cancel();
      } catch (_) {}
      if (nextHandle != null && !nextHandle.isError) {
        try {
          if (_soloud.getIsValidVoiceHandle(nextHandle)) {
            await _soloud.stop(nextHandle);
          }
        } catch (_) {}
      }
      // Keep the preloaded source: the normal end-of-track path uses it via
      // the event-driven fallback instead of reloading from disk.
      return;
    }

    if (!_isPendingLive(p, gen, token)) {
      if (outgoingFadeScheduled) {
        try {
          if (_soloud.getIsValidVoiceHandle(currentHandle)) {
            _soloud.setVolume(currentHandle, 1.0);
          }
        } catch (_) {}
        _crossfadeActive = false;
      }
      try {
        await sub.cancel();
      } catch (_) {}
      if (!nextHandle.isError) {
        try {
          if (_soloud.getIsValidVoiceHandle(nextHandle)) {
            await _soloud.stop(nextHandle);
          }
        } catch (_) {}
      }
      await _disposeSourceIfNotCurrent(source);
      return;
    }
    p.handle = nextHandle;
    p.sub = sub;
    p.scheduledAt = nextStartAt;
    p.commitAt = commitAt;
    p.crossfade = useCrossfade;
    p.fadeDuration = fadeDuration;
    p.wait = nextStartAt - now;
  }

  void _refreshGapless() => unawaited(_armGapless());

  /// Arms a lightweight pending-next entry without touching the audio engine.
  /// Only for tests running with `bindAudio: false`.
  @visibleForTesting
  void debugArmPendingNextForTest() {
    _cancelPendingNext();
    if (_audioBound || _disposed) return;
    final next = planGaplessNextIndex();
    if (next != null) {
      final p = _PendingNext(track: playlist[next]);
      if (crossfade) {
        p.crossfade = true;
        p.fadeDuration = crossfadeDuration;
      }
      _pendingNext = p;
    }
  }

  bool _isPendingLive(_PendingNext p, int gen, int token) =>
      !_disposed &&
      identical(_pendingNext, p) &&
      !p.cancelled &&
      gen == _pendingGen &&
      token == _playToken;

  void _cancelPendingNext() {
    _pendingGen++;
    final p = _pendingNext;
    if (p != null) {
      // Cancelling a crossfade restores the outgoing voice to full volume
      // before its scheduled fade-out reaches silence.
      if (p.crossfade) _restoreCrossfadeOutgoing();
      _discardPending(p, stopHandle: true);
    } else {
      _restoreCrossfadeOutgoing();
    }
  }

  /// Cancels an outgoing crossfade fade (scheduled or in progress) by
  /// restoring the current voice's volume to 1.0. SoLoud's `setVolume` clears
  /// the voice's active volume fader.
  void _restoreCrossfadeOutgoing() {
    if (!_crossfadeActive) return;
    _crossfadeActive = false;
    final h = _handle;
    if (h == null || !_engineReady || !_soloud.isInitialized) return;
    try {
      if (_soloud.getIsValidVoiceHandle(h)) {
        _soloud.setVolume(h, 1.0);
      }
    } catch (_) {}
  }

  void _discardPending(
    _PendingNext p, {
    bool stopHandle = false,
    bool disposeSource = true,
  }) {
    if (p.crossfade) _restoreCrossfadeOutgoing();
    if (identical(_pendingNext, p)) _pendingNext = null;
    if (p.cancelled) return;
    p.cancelled = true;
    final sub = p.sub;
    final handle = p.handle;
    final source = p.source;
    final decodeToken = p.cancelToken;
    p.sub = null;
    p.handle = null;
    p.source = null;
    p.cancelToken = null;
    p.stopScheduled = false;
    decodeToken?.cancel();
    unawaited(
      _cleanupDetached(
        sub: sub,
        handle: handle,
        source: source,
        stopHandle: stopHandle,
        disposeSource: disposeSource,
      ),
    );
  }

  Future<void> _cleanupDetached({
    StreamSubscription<StreamSoundEvent>? sub,
    SoundHandle? handle,
    AudioSource? source,
    required bool stopHandle,
    required bool disposeSource,
  }) async {
    Future<void>? stopFuture;
    if (stopHandle && handle != null && _engineReady && _soloud.isInitialized) {
      try {
        if (_soloud.getIsValidVoiceHandle(handle)) {
          // Invoking stop() issues the native stop synchronously before its
          // first await, so the pending voice is silenced immediately.
          stopFuture = _soloud.stop(handle);
        }
      } catch (_) {}
    }
    if (handle != null) _liveHandles.remove(handle);
    try {
      await sub?.cancel();
    } catch (_) {}
    if (stopFuture != null) {
      try {
        await stopFuture;
      } catch (_) {}
    }
    if (disposeSource && source != null) {
      await _disposeSourceIfNotCurrent(source);
    }
  }

  Future<void> _disposeSourceIfNotCurrent(AudioSource source) async {
    if (!_engineReady || !_soloud.isInitialized) return;
    final current = _source;
    if (current != null && current.soundHash == source.soundHash) return;
    try {
      if (_soloud.isValidAudioSource(source)) {
        await _soloud.disposeSource(source);
      }
    } catch (_) {}
  }

  void _detachPendingForFallback(_PendingNext p) {
    if (identical(_pendingNext, p)) _pendingNext = null;
    p.cancelled = true;
    p.cancelToken = null;
    final sub = p.sub;
    p.sub = null;
    p.handle = null;
    p.source = null;
    sub?.cancel();
  }

  void _resetGaplessCurrentState() {
    _trimStart = Duration.zero;
    _trimEnd = Duration.zero;
    _contentDuration = Duration.zero;
    _positionOffset = Duration.zero;
    _activeStartAt = null;
    _currentStopScheduled = false;
  }

  Duration? _engineNowOrNull() {
    try {
      if (_engineReady && _soloud.isInitialized) return _soloud.getEngineTime();
    } catch (_) {}
    return null;
  }

  /// Schedules a sample-accurate stop for the active voice at the end of its
  /// audible content (trims MP3 trailing padding).
  void _scheduleCurrentTrimStop() {
    if (!gapless ||
        !_audioBound ||
        !_engineReady ||
        !_soloud.isInitialized ||
        _disposed) {
      return;
    }
    if (_trimEnd <= Duration.zero) return;
    final h = _handle;
    if (h == null || !_hasSource) return;
    try {
      if (!_soloud.getIsValidVoiceHandle(h)) return;
      final now = _soloud.getEngineTime();
      final startAt = _activeStartAt;
      final Duration? boundary;
      if (startAt != null) {
        boundary = startAt + _contentDuration;
      } else {
        final elapsed = positionFromRaw(
          _soloud.getPosition(h),
          _positionOffset,
          _contentDuration,
        );
        boundary = scheduledBoundary(
          engineNow: now,
          elapsed: elapsed,
          contentDuration: _contentDuration,
          minLead: Duration.zero,
        );
      }
      if (boundary == null) return;
      _soloud.stopScheduled(h, boundary);
      _currentStopScheduled = true;
    } catch (e) {
      debugPrint('Gapless trim error: $e');
    }
  }

  /// Removes any scheduled stop on the active voice without stopping it now.
  /// (A far-future stop leaves natural end-of-stream detection intact.)
  void _clearCurrentScheduledStop() {
    if (!_currentStopScheduled) return;
    _currentStopScheduled = false;
    final h = _handle;
    if (h == null || !_engineReady || !_soloud.isInitialized) return;
    try {
      if (_soloud.getIsValidVoiceHandle(h)) {
        _soloud.stopScheduled(h, _soloud.getEngineTime() + _farFuture);
      }
    } catch (_) {}
  }

  void _onSoundEvent(AudioSource source, StreamSoundEvent e, int token) {
    if (e.event != SoundEventType.handleIsNoMoreValid) return;
    _liveHandles.remove(e.handle);
    if (_disposed || token != _playToken) return;
    final p = _pendingNext;
    if (p != null && !p.cancelled) {
      if (p.handle == e.handle) {
        // The preloaded/scheduled voice died before taking over. Drop it and
        // let the current track finish through the normal path.
        _discardPending(p, disposeSource: true);
        return;
      }
      if (e.handle == _handle && p.handle != null && p.source != null) {
        var ready = false;
        try {
          ready = _soloud.getIsValidVoiceHandle(p.handle!);
        } catch (_) {}
        if (ready) {
          var atHandOff = true;
          final scheduledAt = p.commitAt ?? p.scheduledAt;
          final now = _engineNowOrNull();
          if (scheduledAt != null &&
              now != null &&
              now + const Duration(milliseconds: 100) < scheduledAt) {
            atHandOff = false;
          }
          if (atHandOff) {
            _commitPendingNext(p);
            return;
          }
          // The current voice ended before the scheduled hand-off. Start the
          // preloaded source now through the event-driven path instead of
          // leaving silence until the scheduled time.
          final nextIdx = playlist.indexOf(p.track);
          final nextSource = p.source!;
          final pendingHandle = p.handle!;
          final pendingSub = p.sub;
          final pendingDecode = p.cancelToken;
          if (identical(_pendingNext, p)) _pendingNext = null;
          p.cancelled = true;
          p.sub = null;
          p.handle = null;
          p.source = null;
          p.cancelToken = null;
          pendingDecode?.cancel();
          unawaited(
            _cleanupDetached(
              sub: pendingSub,
              handle: pendingHandle,
              source: null,
              stopHandle: true,
              disposeSource: false,
            ),
          );
          _handle = null;
          if (nextIdx >= 0 && nextIdx != currentIndex) {
            unawaited(_playIndex(nextIdx, preloadedSource: nextSource));
          } else {
            unawaited(
              _cleanupDetached(
                sub: null,
                handle: null,
                source: nextSource,
                stopHandle: false,
                disposeSource: true,
              ),
            );
            unawaited(_handleComplete());
          }
          return;
        }
      }
    }
    if (e.handle == _handle) {
      _handle = null;
      if (currentTrack?.isStream == true) {
        // A live stream never completes naturally; reconnect instead of
        // advancing to the next playlist entry.
        unawaited(playIndex(currentIndex));
        return;
      }
      unawaited(_handleComplete());
    }
  }

  /// Switches controller state to the scheduled next voice at the hand-off.
  void _commitPendingNext(_PendingNext p) {
    if (!identical(_pendingNext, p) || p.cancelled) return;
    final handle = p.handle;
    final source = p.source;
    if (handle == null || source == null) return;
    final idx = playlist.indexOf(p.track);
    if (idx < 0) {
      _discardPending(p, stopHandle: true, disposeSource: true);
      _handle = null;
      unawaited(_handleComplete());
      return;
    }

    _pendingNext = null;
    p.cancelled = true;
    final nextSub = p.sub;
    final oldHandle = _handle;
    final oldSource = _source;
    final oldSub = _soundSub;
    p.sub = null;
    p.handle = null;
    p.source = null;
    p.cancelToken = null;

    _soundSub = nextSub;
    _handle = handle;
    _source = source;
    _crossfadeActive = false;
    if (oldHandle != null) {
      _liveHandles.remove(oldHandle);
      if (p.crossfade) {
        // The outgoing voice was scheduled to stop at the hand-off; make sure
        // it is gone before its source is disposed.
        try {
          if (_soloud.getIsValidVoiceHandle(oldHandle)) {
            unawaited(_soloud.stop(oldHandle));
          }
        } catch (_) {}
      }
    }
    _liveHandles.add(handle);
    currentIndex = idx;
    selected
      ..clear()
      ..add(idx);
    _completed = false;
    _hasSource = true;
    playing = true;
    _trimStart = p.trimStart;
    _trimEnd = p.trimEnd;
    _contentDuration = p.contentDuration;
    _positionOffset = playbackPositionOffset(
      trimStart: p.trimStart,
      scheduledWait: p.wait,
    );
    // The pending voice was started with playScheduled at a known engine
    // clock time, so its content began exactly at p.scheduledAt.
    _activeStartAt = p.scheduledAt;
    _currentStopScheduled = p.stopScheduled;
    try {
      position = positionFromRaw(
        _soloud.getPosition(handle),
        _positionOffset,
        _contentDuration,
      );
    } catch (_) {
      position = Duration.zero;
    }
    duration = p.contentDuration;
    final track = p.track;
    if (track.duration != duration) track.duration = duration;
    _applyVolume();
    _applyBalance();
    oldSub?.cancel();
    if (oldSource != null && oldSource.soundHash != source.soundHash) {
      unawaited(_disposeSourceIfNotCurrent(oldSource));
    }
    _recordHistory(track);
    _announceTrack(track);
    _savePlaylist();
    notifyListeners();
    unawaited(_armGapless());
  }

  Future<void> _handleComplete() async {
    if (_completed || _disposed) return;
    if (currentTrack?.isStream == true) {
      // Live streams have no natural end; reconnect rather than advancing.
      await playIndex(currentIndex);
      return;
    }
    _completed = true;
    _stopPosTimer();
    _handle = null;
    _crossfadeActive = false;
    _cancelFade(restoreVolume: false);
    _fadeGain = 1.0;
    _applyVolume();
    if (stopAfterCurrent) {
      _cancelPendingNext();
      _resetGaplessCurrentState();
      stopAfterCurrent = false;
      playing = false;
      position = Duration.zero;
      spectrum.reset();
      _clearTrackNotice(resetAnnouncement: true);
      notifyListeners();
      return;
    }
    if (repeat == LoopMode.one) {
      _cancelPendingNext();
      _resetGaplessCurrentState();
      await playIndex(currentIndex);
      return;
    }
    final p = _pendingNext;
    int? nextIdx;
    AudioSource? preloaded;
    if (p != null && !p.cancelled) {
      final idx = playlist.indexOf(p.track);
      if (p.handle == null &&
          p.source != null &&
          idx >= 0 &&
          idx != currentIndex) {
        // Event-driven fallback: reuse the preloaded source.
        nextIdx = idx;
        preloaded = p.source;
        _detachPendingForFallback(p);
      } else {
        _cancelPendingNext();
        if (idx >= 0 && idx != currentIndex) {
          nextIdx = idx;
        }
      }
    }
    nextIdx ??= _nextIndex(auto: true);
    _resetGaplessCurrentState();
    if (nextIdx != null) {
      await _playIndex(nextIdx, preloadedSource: preloaded);
    } else {
      playing = false;
      position = Duration.zero;
      spectrum.reset();
      _clearTrackNotice(resetAnnouncement: true);
      notifyListeners();
    }
  }

  /// Simulates the current track reaching its natural end. Exposed for tests
  /// where the native audio engine is not bound.
  @visibleForTesting
  Future<void> handleTrackCompleteForTest() => _handleComplete();

  // ---------------------------------------------------------------------------
  // Transport
  // ---------------------------------------------------------------------------

  Future<void> playIndex(int index) => _playIndex(index);

  Future<void> _playIndex(int index, {AudioSource? preloadedSource}) async {
    if (index < 0 || index >= playlist.length) return;
    // Supersede any earlier load still in flight; only the newest request may
    // start a voice.
    final token = ++_playToken;
    _cancelPendingNext();
    _cancelFade(restoreVolume: false);
    _fadeGain = 1.0;
    stopAfterCurrent = false;
    currentIndex = index;
    selected
      ..clear()
      ..add(index);
    _completed = false;
    _clearError();
    final track = playlist[index];
    if (!track.isStream) {
      radioState = RadioState.idle;
      radioStatusMessage = null;
      streamMetadata = null;
    }
    if (!_audioBound) {
      // Widget tests / previews run without the native audio engine.
      _resetGaplessCurrentState();
      _hasSource = true;
      playing = true;
      position = Duration.zero;
      if (track.isStream) {
        duration = Duration.zero;
        radioState = RadioState.playing;
        radioStatusMessage = null;
        streamMetadata = null;
      } else {
        duration = track.duration ?? duration;
      }
      _recordHistory(track);
      _announceTrack(track);
      _savePlaylist();
      notifyListeners();
      return;
    }
    final ok = await _ensureEngine();
    if (_disposed || token != _playToken) {
      if (preloadedSource != null) {
        await _disposeSourceIfNotCurrent(preloadedSource);
      }
      return;
    }
    if (!ok) {
      if (preloadedSource != null) {
        await _disposeSourceIfNotCurrent(preloadedSource);
      }
      playing = false;
      _hasSource = false;
      _setError('Audio engine unavailable');
      _savePlaylist();
      notifyListeners();
      return;
    }
    try {
      await _stopVoice();
      if (_disposed || token != _playToken) {
        if (preloadedSource != null) {
          await _disposeSourceIfNotCurrent(preloadedSource);
        }
        return;
      }
      if (track.isStream) {
        await _startRadioPlayback(track, token);
      } else {
        AudioSource? picked;
        final pre = preloadedSource;
        preloadedSource = null;
        if (pre != null) {
          if (_soloud.isValidAudioSource(pre)) {
            picked = pre;
          } else {
            await _disposeSourceIfNotCurrent(pre);
          }
        }
        final AudioSource source =
            picked ??
            (track.isAsset
                ? await _soloud.loadAsset(track.path, mode: LoadMode.memory)
                : await _loadFileSource(track));
        if (_disposed || token != _playToken) {
          try {
            await _soloud.disposeSource(source);
          } catch (_) {}
          return;
        }

        Duration rawLen;
        try {
          rawLen = _soloud.getLength(source);
        } catch (_) {
          rawLen = Duration.zero;
        }
        final effectiveLen = rawLen > Duration.zero
            ? rawLen
            : (track.duration ?? Duration.zero);
        final trim = gapless && rawLen > Duration.zero
            ? playbackTrimForLength(track.gapless, rawLen)
            : GaplessTrim.none(effectiveLen);
        var trimStart = trim.trimStart;
        var content = trim.content;

        _source = source;
        _soundSub = source.soundEvents.listen(
          (e) => _onSoundEvent(source, e, token),
        );
        SoundHandle handle;
        Duration? startAt;
        if (trimStart > Duration.zero) {
          // Start paused and seek past encoder delay so no pre-roll leaks out.
          handle = _soloud.play(source, paused: true);
          try {
            _soloud.seek(handle, trimStart);
          } catch (_) {
            // Cannot seek this source: keep the pre-roll and only trim padding.
            trimStart = Duration.zero;
            if (rawLen > Duration.zero) {
              content = rawLen - trim.trimEnd;
              if (content <= Duration.zero) content = rawLen;
            }
          }
          // Read the engine clock before unpausing: if a mixer buffer runs
          // before the voice actually starts, this is only early (a safe small
          // tail cut), never late.
          startAt = _engineNowOrNull();
          _soloud.setPause(handle, false);
        } else {
          startAt = _engineNowOrNull();
          handle = _soloud.play(source);
        }
        _handle = handle;
        _liveHandles.add(handle);
        _hasSource = true;
        playing = true;
        position = Duration.zero;
        spectrum.reset();
        _trimStart = trimStart;
        _trimEnd = trim.trimEnd;
        _contentDuration = content;
        _positionOffset = trimStart;
        _activeStartAt = startAt;
        _currentStopScheduled = false;
        if (rawLen > Duration.zero) {
          duration = content;
          if (track.duration != content) {
            track.duration = content;
            _savePlaylist();
          }
        } else {
          duration = track.duration ?? Duration.zero;
        }
        _applyVolume();
        _applyBalance();
        _scheduleCurrentTrimStop();
        _startPosTimer();
      }
    } catch (e) {
      debugPrint('Playback error: $e');
      if (_disposed || token != _playToken) return;
      playing = false;
      _hasSource = false;
      _handle = null;
      _resetGaplessCurrentState();
      _setError('Cannot play: ${track.displayTitle}');
    }
    if (_disposed || token != _playToken) return;
    // Only record tracks whose playback actually started.
    if (playing) {
      _recordHistory(track);
      _announceTrack(track);
    }
    _savePlaylist();
    notifyListeners();
    if (playing && !track.isStream) unawaited(_armGapless());
  }

  // ---------------------------------------------------------------------------
  // Internet radio playback
  // ---------------------------------------------------------------------------

  void _setRadioState(RadioState state, {String? message}) {
    if (radioState == state && radioStatusMessage == message) return;
    radioState = state;
    radioStatusMessage = message;
    final sw = _radioStopwatch;
    if (sw != null) {
      if (state == RadioState.playing && playing) {
        if (!sw.isRunning) sw.start();
      } else if (sw.isRunning) {
        sw.stop();
      }
    }
    notifyListeners();
  }

  /// Starts streaming [track] through a SoLoud buffer stream fed by
  /// [RadioStreamSession].
  Future<void> _startRadioPlayback(Track track, int token) async {
    _radioStopwatch?.stop();
    _radioStopwatch = Stopwatch();
    _radioPausedByUser = false;
    _radioReadingPaused = false;
    streamMetadata = null;
    radioState = RadioState.connecting;
    radioStatusMessage = null;
    position = Duration.zero;
    duration = Duration.zero;
    _trimStart = Duration.zero;
    _trimEnd = Duration.zero;
    _contentDuration = Duration.zero;
    _positionOffset = Duration.zero;
    _activeStartAt = null;
    _currentStopScheduled = false;
    _resetGaplessCurrentState();
    final source = _soloud.setBufferStream(
      maxBufferSizeBytes: _radioMaxBufferBytes,
      bufferingType: BufferingType.released,
      bufferingTimeNeeds: 2.0,
      format: BufferType.auto,
      channels: Channels.stereo,
      onBuffering: (isBuffering, handle, time) =>
          _onRadioBuffering(token, isBuffering),
    );
    _source = source;
    final handle = _soloud.play(source);
    _handle = handle;
    _liveHandles.add(handle);
    _hasSource = true;
    playing = true;
    _applyVolume();
    _applyBalance();
    _startPosTimer();
    final session = RadioStreamSession(
      onAudio: (chunk) => _onRadioAudio(token, chunk),
      onStatus: (status) => _onRadioStatus(token, status),
      onMetadata: (meta) => _onRadioMetadata(token, meta),
      onHeaders: (headers) => _onRadioHeaders(token, track, headers),
      onStreamReset: () => _onRadioReset(token),
    );
    _radioSession = session;
    notifyListeners();
    session.start(track.path);
  }

  void _onRadioStatus(int token, RadioStreamStatus status) {
    if (_disposed || token != _playToken) return;
    switch (status.state) {
      case RadioState.connecting:
        _setRadioState(
          status.attempt > 0 ? RadioState.reconnecting : RadioState.connecting,
          message: status.message,
        );
        break;
      case RadioState.buffering:
        _setRadioState(RadioState.buffering, message: status.message);
        break;
      case RadioState.playing:
        if (_radioPausedByUser) break;
        // The SoLoud buffering callback decides when playback actually starts
        // (enough data buffered); the first audio chunk just means the
        // connection is healthy.
        if (radioState == RadioState.connecting ||
            radioState == RadioState.reconnecting) {
          _setRadioState(RadioState.buffering);
        }
        break;
      case RadioState.reconnecting:
        _setRadioState(RadioState.reconnecting, message: status.message);
        break;
      case RadioState.error:
        unawaited(_failRadio(token, status.message ?? 'Stream error'));
        break;
      case RadioState.idle:
        break;
    }
  }

  void _onRadioHeaders(int token, Track track, IcyHeaders headers) {
    if (_disposed || token != _playToken) return;
    final contentType = (headers.contentType ?? '').toLowerCase();
    final looksAac =
        contentType.contains('aac') ||
        contentType.contains('m4a') ||
        contentType.contains('mp4');
    if (looksAac) {
      _radioSession?.stop();
      unawaited(
        _failRadio(
          token,
          'AAC streams are not supported (use MP3, OGG/Opus or FLAC)',
        ),
      );
      return;
    }
    var changed = false;
    final name = headers.name?.trim();
    if (name != null && name.isNotEmpty) {
      final defaultTitle = Track.defaultStreamTitle(track.path);
      if (track.title.trim().isEmpty || track.title == defaultTitle) {
        track.title = name;
        changed = true;
      }
    }
    final bitrate = headers.bitrateKbps;
    if (bitrate != null && bitrate > 0 && track.bitrate == null) {
      track.bitrate = bitrate;
      changed = true;
    }
    final genre = headers.genre?.trim();
    if (genre != null && genre.isNotEmpty && track.genre == null) {
      track.genre = genre;
      changed = true;
    }
    if (changed) _savePlaylist();
    if (radioState == RadioState.connecting ||
        radioState == RadioState.reconnecting) {
      _setRadioState(RadioState.buffering);
    } else if (changed) {
      notifyListeners();
    }
  }

  void _onRadioAudio(int token, Uint8List chunk) {
    if (_disposed || token != _playToken) return;
    if (radioState == RadioState.error) return;
    final source = _source;
    if (source == null || !_engineReady) return;
    try {
      _soloud.addAudioDataStream(source, chunk);
    } on SoLoudPcmBufferFullCppException {
      _radioSession?.forceReconnect();
      return;
    } on SoLoudStreamEndedAlreadyCppException {
      _radioSession?.forceReconnect();
      return;
    } catch (e) {
      debugPrint('Radio stream decode error: $e');
      unawaited(_failRadio(token, _radioDecodeErrorMessage(e)));
      return;
    }
    _updateRadioReading();
  }

  String _radioDecodeErrorMessage(Object error) {
    if (error is SoLoudAudioFormatNotSupportedCppException ||
        error is SoLoudFailedToCreateDecoderCppException ||
        error is SoLoudXiphLibsNotFoundCppException) {
      return 'Unsupported stream format (MP3, OGG/Opus and FLAC are supported)';
    }
    return 'Cannot decode stream: $error';
  }

  void _onRadioBuffering(int token, bool isBuffering) {
    if (_disposed || token != _playToken) return;
    if (_radioPausedByUser) return;
    if (isBuffering) {
      if (radioState == RadioState.playing ||
          radioState == RadioState.buffering) {
        _setRadioState(RadioState.buffering);
      }
    } else {
      if (radioState == RadioState.buffering ||
          radioState == RadioState.playing) {
        _setRadioState(RadioState.playing);
      }
    }
  }

  void _onRadioMetadata(int token, IcyMetadata metadata) {
    if (_disposed || token != _playToken) return;
    streamMetadata = metadata;
    notifyListeners();
  }

  void _onRadioReset(int token) {
    if (_disposed || token != _playToken) return;
    final source = _source;
    if (source != null) {
      try {
        if (_soloud.isValidAudioSource(source)) {
          _soloud.resetBufferStream(source);
        }
      } catch (e) {
        debugPrint('Radio reset error: $e');
      }
    }
    if (radioState == RadioState.playing ||
        radioState == RadioState.buffering) {
      _setRadioState(RadioState.buffering);
    }
    _updateRadioReading();
  }

  /// Applies backpressure to the HTTP stream so the SoLoud buffer stays
  /// bounded, and pauses reading entirely while the user paused playback.
  void _updateRadioReading() {
    final session = _radioSession;
    final source = _source;
    if (session == null || source == null || !_engineReady) return;
    if (_radioPausedByUser) {
      if (!_radioReadingPaused) {
        _radioReadingPaused = true;
        session.pauseReading();
      }
      return;
    }
    int buffered;
    try {
      buffered = _soloud.getBufferSize(source);
    } catch (_) {
      return;
    }
    if (_radioReadingPaused) {
      if (buffered <= _radioLowWaterBytes) {
        _radioReadingPaused = false;
        session.resumeReading();
      }
    } else if (buffered >= _radioHighWaterBytes) {
      _radioReadingPaused = true;
      session.pauseReading();
    }
  }

  Future<void> _failRadio(int token, String message) async {
    if (_disposed || token != _playToken) return;
    radioState = RadioState.error;
    radioStatusMessage = message;
    playing = false;
    _hasSource = false;
    _completed = false;
    _stopPosTimer();
    _radioStopwatch?.stop();
    _radioSession?.stop();
    await _stopVoice();
    if (_disposed || token != _playToken) return;
    _setError(message);
    notifyListeners();
  }

  /// Opens and plays an HTTP(S) internet radio URL. Validates the URL, adds
  /// it to the playlist when it is not already present, and starts playback.
  Future<bool> openStreamUrl(String input) async {
    final validation = validateStreamUrl(input);
    if (!validation.isValid) {
      _setError(validation.error ?? 'Invalid stream URL');
      notifyListeners();
      return false;
    }
    final url = validation.url!;
    var index = playlist.indexWhere((t) => t.isStream && t.path == url);
    if (index < 0) {
      playlist.add(Track.fromStreamUrl(url));
      index = playlist.length - 1;
      _savePlaylist();
      notifyListeners();
    }
    await playIndex(index);
    return playing;
  }

  Future<void> playOrResume() async {
    if (currentIndex < 0 || currentIndex >= playlist.length) {
      if (playlist.isNotEmpty) await playIndex(0);
      return;
    }
    final wasFading = fadingOut;
    _cancelFade();
    if (playing) {
      if (wasFading) {
        // stopWithFade cancelled any pending hand-off; re-arm it.
        unawaited(_armGapless());
        notifyListeners();
      }
      return;
    }
    final h = _handle;
    if (!_hasSource || h == null) {
      await playIndex(currentIndex);
      return;
    }
    final ok = await _ensureEngine();
    if (!ok) {
      await playIndex(currentIndex);
      return;
    }
    if (isStreamTrack) {
      final session = _radioSession;
      if (session == null) {
        await playIndex(currentIndex);
        return;
      }
      try {
        if (_completed || !_soloud.getIsValidVoiceHandle(h)) {
          await playIndex(currentIndex);
          return;
        }
        _radioPausedByUser = false;
        _soloud.setPause(h, false);
      } catch (_) {
        await playIndex(currentIndex);
        return;
      }
      playing = true;
      if (radioState == RadioState.idle) radioState = RadioState.playing;
      final sw = _radioStopwatch;
      if (radioState == RadioState.playing && sw != null && !sw.isRunning) {
        sw.start();
      }
      _startPosTimer();
      _applyVolume();
      _updateRadioReading();
      notifyListeners();
      return;
    }
    try {
      if (_completed || !_soloud.getIsValidVoiceHandle(h)) {
        await playIndex(currentIndex);
        return;
      }
      var pausedPos = position;
      try {
        pausedPos = positionFromRaw(
          _soloud.getPosition(h),
          _positionOffset,
          _contentDuration,
        );
      } catch (_) {}
      final startAt = _engineNowOrNull();
      _soloud.setPause(h, false);
      // Content resumes at pausedPos from this engine-clock instant; reading
      // the clock first keeps the estimate early at worst (never late).
      if (startAt != null) {
        _activeStartAt = startAt - pausedPos;
      }
      playing = true;
      _scheduleCurrentTrimStop();
      _startPosTimer();
      _applyVolume();
      unawaited(_armGapless());
    } catch (_) {
      await playIndex(currentIndex);
    }
    notifyListeners();
  }

  Future<void> pause() async {
    _cancelFade();
    // A scheduled next voice keeps counting down while the current one is
    // paused, so cancel it and re-arm relative to the resumed position later.
    _cancelPendingNext();
    if (isStreamTrack) {
      _radioPausedByUser = true;
      _radioStopwatch?.stop();
      _radioReadingPaused = true;
      _radioSession?.pauseReading();
    }
    final h = _handle;
    if (h != null && _engineReady) {
      try {
        if (_soloud.getIsValidVoiceHandle(h)) _soloud.setPause(h, true);
      } catch (_) {}
    }
    _activeStartAt = null;
    playing = false;
    spectrum.reset();
    notifyListeners();
  }

  Future<void> togglePlay() async {
    if (playing) {
      await pause();
    } else {
      await playOrResume();
    }
  }

  Future<void> stop() async {
    _cancelFade(restoreVolume: false);
    stopAfterCurrent = false;
    _playToken++;
    _cancelPendingNext();
    await _stopVoice();
    _fadeGain = 1.0;
    _resetGaplessCurrentState();
    playing = false;
    _completed = false;
    _hasSource = false;
    position = Duration.zero;
    duration = currentTrack?.isStream == true
        ? Duration.zero
        : currentTrack?.duration ?? Duration.zero;
    radioState = RadioState.idle;
    radioStatusMessage = null;
    streamMetadata = null;
    spectrum.reset();
    _clearTrackNotice(resetAnnouncement: true);
    _applyVolume();
    notifyListeners();
  }

  /// Fades the engine volume to silence over [fadeDuration], then stops.
  ///
  /// The ramp is applied to the engine volume only; [volume] (displayed and
  /// persisted) is untouched, and the engine is restored to it afterwards.
  Future<void> stopWithFade({
    Duration fadeDuration = const Duration(seconds: 3),
  }) async {
    if (!playing || !_hasSource || fadeDuration <= Duration.zero) {
      await stop();
      return;
    }
    // Stopping with a fadeout must not hand off to a scheduled next track.
    _cancelPendingNext();
    _fadeTimer?.cancel();
    final token = ++_fadeToken;
    fadingOut = true;
    _fadeGain = 1.0;
    _applyVolume();
    const stepMs = 50;
    var elapsedMs = 0;
    _fadeTimer = Timer.periodic(const Duration(milliseconds: stepMs), (timer) {
      if (_disposed || token != _fadeToken) {
        timer.cancel();
        return;
      }
      elapsedMs += stepMs;
      final t = elapsedMs / fadeDuration.inMilliseconds;
      if (t >= 1.0) {
        timer.cancel();
        _fadeTimer = null;
        _fadeGain = 0.0;
        _applyVolume();
        unawaited(stop());
        return;
      }
      _fadeGain = 1.0 - t;
      _applyVolume();
    });
    notifyListeners();
  }

  /// Cancels an in-progress fade. Restores the engine volume immediately
  /// unless [restoreVolume] is false (used when a voice is being torn down).
  void _cancelFade({bool restoreVolume = true}) {
    final wasFading = fadingOut || _fadeGain != 1.0;
    _fadeTimer?.cancel();
    _fadeTimer = null;
    _fadeToken++;
    fadingOut = false;
    if (restoreVolume) {
      _fadeGain = 1.0;
      if (wasFading) _applyVolume();
    }
  }

  int? _nextIndex({bool auto = false}) {
    if (playlist.isEmpty) return null;
    if (shuffle && playlist.length > 1) {
      final rnd = Random();
      var r = rnd.nextInt(playlist.length);
      if (r == currentIndex) r = (r + 1) % playlist.length;
      return r;
    }
    if (currentIndex + 1 < playlist.length) return currentIndex + 1;
    if (repeat == LoopMode.all) return 0;
    if (!auto) return 0; // Manual "next" wraps around.
    return null;
  }

  Future<void> next() async {
    stopAfterCurrent = false;
    final i = _nextIndex();
    if (i != null) await playIndex(i);
  }

  Future<void> previous() async {
    if (playlist.isEmpty) return;
    stopAfterCurrent = false;
    if (!isStreamTrack && position.inSeconds > 3 && _hasSource) {
      await seek(Duration.zero);
      return;
    }
    int i;
    if (shuffle && playlist.length > 1) {
      i = Random().nextInt(playlist.length);
      if (i == currentIndex) i = (i + 1) % playlist.length;
    } else {
      i = currentIndex <= 0 ? playlist.length - 1 : currentIndex - 1;
    }
    await playIndex(i);
  }

  /// Jumps [delta] tracks forward (positive) or backward (negative), wrapping
  /// around the playlist like manual next / previous. Used by the Winamp
  /// numpad `1` / `3` (jump 10 tracks) shortcuts.
  Future<void> skipTracks(int delta) async {
    if (playlist.isEmpty) return;
    stopAfterCurrent = false;
    final len = playlist.length;
    final base = currentIndex < 0 ? 0 : currentIndex;
    final target = ((base + delta) % len + len) % len;
    await playIndex(target);
  }

  Future<void> seek(Duration d) async {
    if (!_hasSource || isStreamTrack) return;
    final maxMs = max(0, duration.inMilliseconds);
    final clamped = Duration(
      milliseconds: d.inMilliseconds.clamp(0, maxMs).toInt(),
    );
    position = clamped;
    notifyListeners();
    // The pending hand-off was scheduled for the old end position.
    _cancelPendingNext();
    final h = _handle;
    _clearCurrentScheduledStop();
    // Read the engine clock before seeking: the new position starts playing
    // from the next mixer buffer, so this stays early (never late).
    final startAt = playing ? _engineNowOrNull() : null;
    if (h != null && _engineReady && _soloud.getIsValidVoiceHandle(h)) {
      try {
        _soloud.seek(h, clamped + _trimStart);
        _positionOffset = _trimStart;
        _activeStartAt = playing && startAt != null ? startAt - clamped : null;
      } catch (_) {
        _activeStartAt = null;
      }
      if (playing) _scheduleCurrentTrimStop();
    } else {
      _positionOffset = _trimStart;
      _activeStartAt = null;
    }
    if (_audioBound) unawaited(_armGapless());
  }

  Future<void> seekFraction(double f) async {
    if (duration.inMilliseconds <= 0) return;
    final ms = (duration.inMilliseconds * f.clamp(0.0, 1.0)).round();
    await seek(Duration(milliseconds: ms));
  }

  void setVolume(double v) {
    volume = v.clamp(0.0, 1.0);
    if (volume > 0 && muted) {
      muted = false;
      _prefs.setBool('muted', muted);
    }
    _prefs.setDouble('volume', volume);
    _applyVolume();
    notifyListeners();
  }

  void setBalance(double v) {
    balance = v.clamp(-1.0, 1.0).toDouble();
    _prefs.setDouble('balance', balance);
    _applyBalance();
    notifyListeners();
  }

  void toggleMute() {
    muted = !muted;
    _prefs.setBool('muted', muted);
    _applyVolume();
    notifyListeners();
  }

  void toggleShuffle() => setShuffle(!shuffle);

  void setShuffle(bool value) {
    if (shuffle == value) return;
    shuffle = value;
    _prefs.setBool('shuffle', shuffle);
    _refreshGapless();
    notifyListeners();
  }

  void cycleRepeat() =>
      setRepeat(LoopMode.values[(repeat.index + 1) % LoopMode.values.length]);

  void setRepeat(LoopMode value) {
    if (repeat == value) return;
    repeat = value;
    _prefs.setInt('repeat', repeat.index);
    _refreshGapless();
    notifyListeners();
  }

  /// Enables or disables gapless hand-off and encoder delay/padding trimming.
  void toggleGapless() {
    gapless = !gapless;
    _prefs.setBool('gapless', gapless);
    if (!gapless && !crossfade) {
      _cancelPendingNext();
    } else {
      _refreshGapless();
      if (gapless) _scheduleCurrentTrimStop();
    }
    notifyListeners();
  }

  /// Enables or disables crossfading between consecutive tracks and persists
  /// the setting. With crossfade off, gapless behavior is unchanged.
  void toggleCrossfade() {
    crossfade = !crossfade;
    _prefs.setBool('crossfade', crossfade);
    // Re-evaluate the pending hand-off: crossfading off re-arms a plain
    // gapless hand-off (or cancels it when gapless is also off).
    _refreshGapless();
    notifyListeners();
  }

  /// Sets the crossfade length in seconds (clamped to 1–10) and persists it.
  void setCrossfadeSeconds(int seconds) {
    final clamped = seconds.clamp(1, 10);
    if (clamped == crossfadeSeconds) return;
    crossfadeSeconds = clamped;
    _prefs.setInt('crossfadeSeconds', crossfadeSeconds);
    _refreshGapless();
    notifyListeners();
  }

  /// Enables or disables system-wide desktop hotkeys and persists the choice.
  void setGlobalHotkeysEnabled(bool enabled) {
    if (globalHotkeysEnabled == enabled) return;
    globalHotkeysEnabled = enabled;
    _prefs.setBool('globalHotkeysEnabled', enabled);
    notifyListeners();
  }

  void toggleGlobalHotkeys() => setGlobalHotkeysEnabled(!globalHotkeysEnabled);

  /// Toggles the main timer between elapsed and remaining time.
  void toggleTimeDisplay() {
    timeRemaining = !timeRemaining;
    _prefs.setBool('timeRemaining', timeRemaining);
    notifyListeners();
  }

  /// Selects the visualizer mode (bars or oscilloscope) and persists it.
  void setVisualizerMode(VisualizerMode mode) {
    if (visualizerMode == mode) return;
    visualizerMode = mode;
    _prefs.setString('visualizerMode', mode.name);
    notifyListeners();
  }

  /// Selects the visualizer style (classic or dots) and persists it.
  void setVisualizerStyle(VisualizerStyle style) {
    if (visualizerStyle == style) return;
    visualizerStyle = style;
    _prefs.setString('visualizerStyle', style.name);
    notifyListeners();
  }

  /// Toggles the transient track-change notifier and persists the setting.
  void toggleTrackNotifier() {
    trackNotifierEnabled = !trackNotifierEnabled;
    _prefs.setBool('trackNotifier', trackNotifierEnabled);
    if (!trackNotifierEnabled) _clearTrackNotice();
    notifyListeners();
  }

  /// Immediately hides any visible track-change notice.
  void dismissTrackNotice() {
    if (trackNotice == null) return;
    _clearTrackNotice();
    notifyListeners();
  }

  void _announceTrack(Track track) {
    if (!trackNotifierEnabled || _disposed) return;
    final key = '${track.id}|${track.path}';
    if (_lastAnnouncedTrackKey == key) return;
    _lastAnnouncedTrackKey = key;
    trackNotice = TrackNotification.fromTrack(++_noticeSequence, track);
  }

  void _clearTrackNotice({bool resetAnnouncement = false}) {
    trackNotice = null;
    if (resetAnnouncement) _lastAnnouncedTrackKey = null;
  }

  /// Selects the ReplayGain loudness compensation mode and persists it.
  void setReplayGainMode(ReplayGainMode mode) {
    if (replayGainMode == mode) return;
    replayGainMode = mode;
    _prefs.setString('replayGainMode', mode.name);
    _applyVolume();
    notifyListeners();
  }

  /// Toggles stopping playback after the current track finishes.
  void toggleStopAfterCurrent() {
    stopAfterCurrent = !stopAfterCurrent;
    if (stopAfterCurrent) {
      _cancelPendingNext();
    } else {
      _refreshGapless();
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Window visibility
  // ---------------------------------------------------------------------------

  void toggleEqWindow() {
    showEq = !showEq;
    _prefs.setBool('showEq', showEq);
    notifyListeners();
  }

  void togglePlaylistWindow() {
    showPlaylist = !showPlaylist;
    _prefs.setBool('showPlaylist', showPlaylist);
    notifyListeners();
  }

  void _loadSkinSelection() {
    final themeName = _prefs.getString('theme');
    theme = AppTheme.values.firstWhere(
      (t) => t.name == themeName,
      orElse: () => AppTheme.original,
    );
    activeSkinKey = theme.name;
    Skin.applyTheme(theme);

    // Restore a previously opened .wsz skin so it stays selectable even when
    // a built-in theme is currently active.
    final wszPath = _prefs.getString('wszSkinPath');
    if (wszPath != null && wszPath.isNotEmpty) {
      try {
        wszSkin = loadWszSkinFileSync(wszPath);
      } catch (e) {
        debugPrint('Unable to restore .wsz skin "$wszPath": $e');
        wszSkin = null;
        _prefs.remove('wszSkinPath');
      }
    }

    final skinKey = _prefs.getString('skinKey');
    if (skinKey == null || skinKey == theme.name) return;
    final custom = _customSkinByKey(skinKey);
    if (custom != null) {
      activeSkinKey = custom.key;
      Skin.applySkinTheme(custom);
    } else {
      _prefs.remove('skinKey');
    }
  }

  SkinTheme? _customSkinByKey(String key) {
    for (final skin in bundledSkins) {
      if (skin.key == key) return skin;
    }
    if (wszSkin?.key == key) return wszSkin;
    return null;
  }

  /// Built-in themes followed by bundled JSON skins and the loaded `.wsz`
  /// skin, in the order used by Alt+S and the Theme menu.
  List<SkinTheme> get availableThemes => [
    ...SkinTheme.all,
    ...bundledSkins,
    ?wszSkin,
  ];

  /// Collapses or restores the main player window to its title bar.
  void toggleMainShade() {
    shadeMain = !shadeMain;
    _prefs.setBool('shadeMain', shadeMain);
    notifyListeners();
  }

  /// Collapses or restores the equalizer window to its title bar.
  void toggleEqShade() {
    shadeEq = !shadeEq;
    _prefs.setBool('shadeEq', shadeEq);
    notifyListeners();
  }

  /// Collapses or restores the playlist window to its title bar.
  void togglePlaylistShade() {
    shadePlaylist = !shadePlaylist;
    _prefs.setBool('shadePlaylist', shadePlaylist);
    notifyListeners();
  }

  /// Toggles whether the desktop window stays above other windows.
  void toggleAlwaysOnTop() {
    alwaysOnTop = !alwaysOnTop;
    _prefs.setBool('alwaysOnTop', alwaysOnTop);
    notifyListeners();
  }

  /// Sets the desktop zoom, snapped to half steps between 1x and 3x.
  void setZoom(double value) {
    final next = normalizeZoom(value);
    if (next == zoom) return;
    zoom = next;
    _prefs.setDouble('zoom', zoom);
    notifyListeners();
  }

  void zoomIn() => setZoom(zoom + kZoomStep);

  void zoomOut() => setZoom(zoom - kZoomStep);

  void resetZoom() => setZoom(kZoomMin);

  /// Toggles between 100% and 200% (Winamp-style double size).
  void toggleDoubleSize() => setZoom(zoom == 2.0 ? kZoomMin : 2.0);

  /// Restores all panels (Main Player, Equalizer and Playlist Editor).
  void setTheme(AppTheme t) {
    if (activeSkinKey == t.name && Skin.theme.key == t.name) return;
    theme = t;
    activeSkinKey = t.name;
    _prefs.setString('theme', t.name);
    _prefs.remove('skinKey');
    Skin.applyTheme(t);
    notifyListeners();
  }

  /// Activates a built-in, bundled JSON or `.wsz` theme.
  void setSkinTheme(SkinTheme t) {
    final builtIn = t.builtIn;
    if (builtIn != null) {
      setTheme(builtIn);
      return;
    }
    if (activeSkinKey == t.key && Skin.theme.key == t.key) return;
    activeSkinKey = t.key;
    _prefs.setString('skinKey', t.key);
    Skin.applySkinTheme(t);
    notifyListeners();
  }

  /// Registers a parsed `.wsz` skin, persists its path and activates it.
  void setWszSkin(SkinTheme skin) {
    if (skin.isBuiltIn) return;
    wszSkin = skin;
    activeSkinKey = skin.key;
    _prefs.setString('skinKey', skin.key);
    final path = skin.source;
    if (path != null && path.isNotEmpty) {
      _prefs.setString('wszSkinPath', path);
    }
    Skin.applySkinTheme(skin);
    notifyListeners();
  }

  /// Adds bundled JSON skins (e.g. loaded asynchronously at startup) and
  /// re-applies the persisted selection if it refers to one of them.
  void registerBundledSkins(Iterable<SkinTheme> skins) {
    var added = false;
    for (final skin in skins) {
      if (skin.isBuiltIn) continue;
      if (bundledSkins.any((s) => s.key == skin.key)) continue;
      bundledSkins.add(skin);
      added = true;
    }
    if (!added) return;
    final key = _prefs.getString('skinKey');
    final active = key == null ? null : _customSkinByKey(key);
    if (active != null && active.key == key) {
      activeSkinKey = active.key;
      Skin.applySkinTheme(active);
    }
    notifyListeners();
  }

  /// Cycles through built-in and loaded custom themes (Alt+S).
  void cycleTheme() {
    final themes = availableThemes;
    if (themes.isEmpty) return;
    final index = themes.indexWhere((t) => t.key == activeSkinKey);
    setSkinTheme(themes[(index + 1) % themes.length]);
  }

  void showAllPanels() {
    showEq = true;
    showPlaylist = true;
    _prefs.setBool('showEq', showEq);
    _prefs.setBool('showPlaylist', showPlaylist);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Playlist
  // ---------------------------------------------------------------------------

  List<int> get visibleIndices {
    final q = filter.trim().toLowerCase();
    if (q.isEmpty) return List<int>.generate(playlist.length, (i) => i);
    return [
      for (var i = 0; i < playlist.length; i++)
        if ('${playlist[i].displayTitle} ${playlist[i].path} ${playlist[i].album ?? ''}'
            .toLowerCase()
            .contains(q))
          i,
    ];
  }

  void setFilter(String value) {
    filter = value;
    notifyListeners();
  }

  void clearFilterAndSelection() {
    filter = '';
    selected.clear();
    if (currentIndex >= 0 && currentIndex < playlist.length) {
      selected.add(currentIndex);
    }
    notifyListeners();
  }

  /// Adds files synchronously (so playback can start immediately) and probes
  /// tags/duration in the background, updating tracks as results arrive.
  static String _pathKey(String path) {
    if (isStreamUrl(path)) return path;
    var key = path.replaceAll('\\', '/');
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      key = key.toLowerCase();
    }
    return key;
  }

  void addFiles(List<String> paths) {
    addEntries([for (final path in paths) PlaylistEntry(path: path)]);
  }

  /// Adds [entries] (from a playlist import or plain paths), using any title
  /// and duration metadata carried by the entries as initial track metadata.
  void addEntries(List<PlaylistEntry> entries) {
    if (entries.isEmpty) return;
    final wasEmpty = playlist.isEmpty;
    final existing = <String>{
      for (final t in playlist)
        if (!t.isAsset) _pathKey(t.path),
    };
    final added = <Track>[];
    final toProbe = <Track>[];
    for (final entry in entries) {
      final path = entry.path;
      if (path.isEmpty || !existing.add(_pathKey(path))) continue;
      final stream = entry.isStream;
      final t = stream
          ? Track.fromStreamUrl(path, title: entry.title)
          : Track.fromPath(path, title: entry.title, duration: entry.duration);
      playlist.add(t);
      added.add(t);
      // Streams carry no local tags/duration to probe.
      if (stream) continue;
      // Entries that already carry title and duration are ready to display;
      // only probe files whose metadata is still missing.
      if (entry.title == null || entry.duration == null) toProbe.add(t);
    }
    if (wasEmpty && playlist.isNotEmpty) {
      currentIndex = 0;
      selected
        ..clear()
        ..add(0);
    }
    if (added.isNotEmpty) {
      _refreshGapless();
      _savePlaylist();
      notifyListeners();
      if (toProbe.isNotEmpty) unawaited(_probeMetadata(toProbe));
    }
  }

  Future<void> _probeMetadata(List<Track> tracks) async {
    tracks = [
      for (final t in tracks)
        if (!t.isStream) t,
    ];
    if (tracks.isEmpty) return;
    const batch = 4;
    for (var i = 0; i < tracks.length; i += batch) {
      final chunk = tracks.sublist(i, min(i + batch, tracks.length));
      final results = await Future.wait(
        chunk.map((t) => probeTrackMetadata(t.path)),
      );
      if (_disposed) return;
      var changed = false;
      for (var j = 0; j < chunk.length; j++) {
        final meta = results[j];
        if (meta == null) continue;
        final t = chunk[j];
        if (!playlist.contains(t)) continue;
        final wasCurrent = identical(currentTrack, t);
        t.applyMetadata(meta);
        if (wasCurrent) {
          if (meta.duration != null && meta.duration! > duration) {
            duration = meta.duration!;
          }
          // ReplayGain tags arrive with the probe; refresh the engine gain.
          _applyVolume();
        }
        changed = true;
      }
      if (changed) {
        _savePlaylist();
        notifyListeners();
      }
    }
  }

  void toggleSelect(int index) {
    if (index < 0 || index >= playlist.length) return;
    if (!selected.remove(index)) selected.add(index);
    notifyListeners();
  }

  /// Replaces the selection with just [index] (keyboard navigation in the
  /// playlist editor). Playback is not affected.
  void selectOnly(int index) {
    if (index < 0 || index >= playlist.length) return;
    selected
      ..clear()
      ..add(index);
    notifyListeners();
  }

  /// Moves a playlist entry to [newIndex] (final index, as given by
  /// [ReorderableListView.onReorderItem]).
  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= playlist.length) return;
    newIndex = newIndex.clamp(0, playlist.length - 1);
    if (newIndex == oldIndex) return;
    final current = currentTrack;
    final selectedTracks = [
      for (final i in selected)
        if (i >= 0 && i < playlist.length) playlist[i],
    ];
    final moved = playlist.removeAt(oldIndex);
    playlist.insert(newIndex, moved);
    currentIndex = current == null ? -1 : playlist.indexOf(current);
    selected
      ..clear()
      ..addAll([
        for (final t in selectedTracks)
          if (playlist.contains(t)) playlist.indexOf(t),
      ]);
    _refreshGapless();
    _savePlaylist();
    notifyListeners();
  }

  void removeSelected() {
    if (selected.isEmpty || playlist.isEmpty) return;
    _cancelPendingNext();
    final current = currentTrack;
    final removingCurrent =
        currentIndex >= 0 && selected.contains(currentIndex);
    final indices = selected.toList()..sort((a, b) => b.compareTo(a));
    for (final i in indices) {
      if (i >= 0 && i < playlist.length) playlist.removeAt(i);
    }
    selected.clear();

    if (playlist.isEmpty) {
      currentIndex = -1;
      _resetPlayback();
    } else if (removingCurrent) {
      final newIndex = currentIndex.clamp(0, playlist.length - 1);
      currentIndex = newIndex;
      selected.add(newIndex);
      playIndex(newIndex);
    } else {
      final idx = current == null ? -1 : playlist.indexOf(current);
      currentIndex = idx;
      if (currentIndex >= 0) selected.add(currentIndex);
      _refreshGapless();
    }
    _savePlaylist();
    notifyListeners();
  }

  void toggleSelectAll() {
    final vis = visibleIndices;
    if (vis.isEmpty) return;
    final allSelected = vis.every(selected.contains);
    if (allSelected) {
      selected.removeAll(vis);
    } else {
      selected.addAll(vis);
    }
    notifyListeners();
  }

  /// Selects every visible playlist entry.
  void selectAllVisible() {
    final vis = visibleIndices;
    if (vis.isEmpty) return;
    selected.addAll(vis);
    notifyListeners();
  }

  /// Inverts the selection among visible playlist entries.
  void invertSelection() {
    final vis = visibleIndices;
    if (vis.isEmpty) return;
    for (final i in vis) {
      if (!selected.remove(i)) selected.add(i);
    }
    notifyListeners();
  }

  /// Moves the selected entries one step up ([delta] < 0) or down
  /// ([delta] > 0) in the playlist, keeping the current track attached.
  void moveSelection(int delta) {
    if (playlist.length < 2 || delta == 0) return;
    final current = currentTrack;
    final sel = selected.where((i) => i >= 0 && i < playlist.length).toSet();
    if (sel.isEmpty) {
      if (currentIndex >= 0) {
        sel.add(currentIndex);
      } else {
        return;
      }
    }
    final entries = <({Track track, bool sel})>[
      for (var i = 0; i < playlist.length; i++)
        (track: playlist[i], sel: sel.contains(i)),
    ];
    var changed = false;
    if (delta < 0) {
      for (var i = 1; i < entries.length; i++) {
        if (entries[i].sel && !entries[i - 1].sel) {
          final tmp = entries[i - 1];
          entries[i - 1] = entries[i];
          entries[i] = tmp;
          changed = true;
        }
      }
    } else {
      for (var i = entries.length - 2; i >= 0; i--) {
        if (entries[i].sel && !entries[i + 1].sel) {
          final tmp = entries[i + 1];
          entries[i + 1] = entries[i];
          entries[i] = tmp;
          changed = true;
        }
      }
    }
    if (!changed) return;
    playlist
      ..clear()
      ..addAll(entries.map((e) => e.track));
    selected
      ..clear()
      ..addAll([
        for (var i = 0; i < entries.length; i++)
          if (entries[i].sel) i,
      ]);
    currentIndex = current == null ? -1 : playlist.indexOf(current);
    _refreshGapless();
    _savePlaylist();
    notifyListeners();
  }

  void sortBy(String key) {
    if (playlist.length < 2) return;
    final current = currentTrack;
    int cmp(Track a, Track b) {
      switch (key) {
        case 'artist':
          return a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
        case 'album':
          return (a.album ?? '').toLowerCase().compareTo(
            (b.album ?? '').toLowerCase(),
          );
        case 'duration':
          return (a.duration?.inMilliseconds ?? 1 << 60).compareTo(
            b.duration?.inMilliseconds ?? 1 << 60,
          );
        case 'filename':
        case 'file':
          final an = p.basename(a.path.replaceAll('\\', '/')).toLowerCase();
          final bn = p.basename(b.path.replaceAll('\\', '/')).toLowerCase();
          final c = an.compareTo(bn);
          return c != 0
              ? c
              : a.path.toLowerCase().compareTo(b.path.toLowerCase());
        case 'path':
          return a.path.toLowerCase().compareTo(b.path.toLowerCase());
        case 'title':
        default:
          return a.displayTitle.toLowerCase().compareTo(
            b.displayTitle.toLowerCase(),
          );
      }
    }

    playlist.sort(cmp);
    currentIndex = current == null ? -1 : playlist.indexOf(current);
    selected
      ..clear()
      ..addAll([if (currentIndex >= 0) currentIndex]);
    _refreshGapless();
    _savePlaylist();
    notifyListeners();
  }

  void shufflePlaylist() {
    if (playlist.length < 2) return;
    final current = currentTrack;
    playlist.shuffle(Random());
    currentIndex = current == null ? -1 : playlist.indexOf(current);
    selected
      ..clear()
      ..addAll([if (currentIndex >= 0) currentIndex]);
    _refreshGapless();
    _savePlaylist();
    notifyListeners();
  }

  /// Reverses the playlist order, keeping the current track attached.
  void reversePlaylist() {
    if (playlist.length < 2) return;
    final current = currentTrack;
    final selectedTracks = [
      for (final i in selected)
        if (i >= 0 && i < playlist.length) playlist[i],
    ];
    final reversed = playlist.reversed.toList();
    playlist
      ..clear()
      ..addAll(reversed);
    currentIndex = current == null ? -1 : playlist.indexOf(current);
    selected
      ..clear()
      ..addAll([
        for (final t in selectedTracks)
          if (playlist.contains(t)) playlist.indexOf(t),
      ]);
    if (selected.isEmpty && currentIndex >= 0) selected.add(currentIndex);
    _refreshGapless();
    _savePlaylist();
    notifyListeners();
  }

  /// Keeps only the selected entries. Returns the number of removed entries.
  int cropToSelected() {
    if (selected.isEmpty || playlist.isEmpty) return 0;
    final keep = <Track>[
      for (var i = 0; i < playlist.length; i++)
        if (selected.contains(i)) playlist[i],
    ];
    if (keep.isEmpty || keep.length == playlist.length) return 0;
    _cancelPendingNext();
    final removed = playlist.length - keep.length;
    final current = currentTrack;
    playlist
      ..clear()
      ..addAll(keep);
    final idx = current == null ? -1 : playlist.indexOf(current);
    if (idx >= 0) {
      currentIndex = idx;
      selected
        ..clear()
        ..add(currentIndex);
      _refreshGapless();
    } else {
      currentIndex = 0;
      selected
        ..clear()
        ..add(0);
      playIndex(0);
    }
    _savePlaylist();
    notifyListeners();
    return removed;
  }

  /// Selects the first visible playlist entry.
  void selectFirst() {
    final vis = visibleIndices;
    if (vis.isEmpty) return;
    selectOnly(vis.first);
  }

  /// Selects the last visible playlist entry.
  void selectLast() {
    final vis = visibleIndices;
    if (vis.isEmpty) return;
    selectOnly(vis.last);
  }

  /// Indices of non-asset, non-stream entries whose local files no longer
  /// exist.
  List<int> missingFileIndices() {
    final out = <int>[];
    for (var i = 0; i < playlist.length; i++) {
      final t = playlist[i];
      if (t.isAsset || t.isStream || t.path.isEmpty) continue;
      if (!File(t.path).existsSync()) out.add(i);
    }
    return out;
  }

  /// Removes playlist entries whose local files no longer exist (asset tracks
  /// are skipped). Returns the number of removed entries.
  int removeMissingFiles() {
    final dead = missingFileIndices();
    if (dead.isEmpty) return 0;
    _cancelPendingNext();
    final deadSet = dead.toSet();
    final current = currentTrack;
    final removingCurrent = currentIndex >= 0 && deadSet.contains(currentIndex);
    final selectedTracks = [
      for (final i in selected)
        if (i >= 0 && i < playlist.length && !deadSet.contains(i)) playlist[i],
    ];
    final keep = <Track>[
      for (var i = 0; i < playlist.length; i++)
        if (!deadSet.contains(i)) playlist[i],
    ];
    playlist
      ..clear()
      ..addAll(keep);
    if (playlist.isEmpty) {
      currentIndex = -1;
      selected.clear();
      _resetPlayback();
    } else if (removingCurrent) {
      final newIndex = currentIndex.clamp(0, playlist.length - 1);
      currentIndex = newIndex;
      selected
        ..clear()
        ..add(newIndex);
      playIndex(newIndex);
    } else {
      currentIndex = current == null ? -1 : playlist.indexOf(current);
      selected
        ..clear()
        ..addAll([
          for (final t in selectedTracks)
            if (playlist.contains(t)) playlist.indexOf(t),
        ]);
      if (selected.isEmpty && currentIndex >= 0) selected.add(currentIndex);
      _refreshGapless();
    }
    _savePlaylist();
    notifyListeners();
    return dead.length;
  }

  void clearPlaylist() {
    playlist.clear();
    currentIndex = -1;
    selected.clear();
    filter = '';
    _resetPlayback();
    _savePlaylist();
    notifyListeners();
  }

  void _resetPlayback() {
    _playToken++;
    _cancelPendingNext();
    _resetGaplessCurrentState();
    playing = false;
    position = Duration.zero;
    duration = Duration.zero;
    _hasSource = false;
    _completed = false;
    radioState = RadioState.idle;
    radioStatusMessage = null;
    streamMetadata = null;
    spectrum.reset();
    _clearTrackNotice(resetAnnouncement: true);
    unawaited(_stopVoice());
  }

  // ---------------------------------------------------------------------------
  // Recently played history & bookmarks
  // ---------------------------------------------------------------------------

  void _recordHistory(Track track) {
    HistoryStore.record(
      history,
      HistoryEntry(
        path: track.path,
        title: track.title,
        artist: track.artist,
        timestamp: DateTime.now(),
      ),
    );
    _prefs.setString(
      HistoryStore.historyPrefsKey,
      HistoryStore.encodeHistory(history),
    );
  }

  void _saveBookmarks() {
    _prefs.setString(
      HistoryStore.bookmarksPrefsKey,
      HistoryStore.encodeBookmarks(bookmarks),
    );
  }

  int _playlistIndexForPath(String path) {
    final asset = HistoryStore.isAssetPath(path);
    final key = HistoryStore.pathKey(path);
    return playlist.indexWhere(
      (t) => asset
          ? t.isAsset && t.path == path
          : !t.isAsset && HistoryStore.pathKey(t.path) == key,
    );
  }

  /// Adds a saved entry (history/bookmark) to the playlist unless its path is
  /// already present. Returns true when a new track was added.
  bool addEntryToPlaylist({
    required String path,
    required String title,
    required String artist,
  }) {
    if (path.isEmpty) return false;
    if (_playlistIndexForPath(path) >= 0) return false;
    final Track track;
    if (isStreamUrl(path)) {
      track = Track.fromStreamUrl(path, title: title, artist: artist);
    } else {
      final fallback = Track.fromPath(path);
      track = Track(
        id: '${DateTime.now().microsecondsSinceEpoch}_${path.hashCode}',
        title: title.trim().isEmpty ? fallback.title : title,
        artist: artist.trim().isEmpty ? fallback.artist : artist,
        path: path,
        isAsset: HistoryStore.isAssetPath(path),
      );
    }
    playlist.add(track);
    _refreshGapless();
    _savePlaylist();
    notifyListeners();
    return true;
  }

  /// Plays a saved entry, adding it to the playlist first when missing.
  /// Returns false (and reports an error) when the file no longer exists.
  Future<bool> playEntry({
    required String path,
    required String title,
    required String artist,
  }) async {
    if (path.isEmpty || HistoryStore.isPathMissing(path)) {
      _setError('File not found: ${title.isEmpty ? path : title}');
      notifyListeners();
      return false;
    }
    var index = _playlistIndexForPath(path);
    if (index < 0) {
      addEntryToPlaylist(path: path, title: title, artist: artist);
      index = _playlistIndexForPath(path);
    }
    if (index < 0) return false;
    await playIndex(index);
    return playing;
  }

  void removeHistoryAt(int index) {
    if (index < 0 || index >= history.length) return;
    history.removeAt(index);
    _prefs.setString(
      HistoryStore.historyPrefsKey,
      HistoryStore.encodeHistory(history),
    );
    notifyListeners();
  }

  void clearHistory() {
    if (history.isEmpty) return;
    history.clear();
    _prefs.setString(
      HistoryStore.historyPrefsKey,
      HistoryStore.encodeHistory(history),
    );
    notifyListeners();
  }

  bool isPathBookmarked(String path) =>
      HistoryStore.isBookmarked(bookmarks, path);

  bool get isCurrentTrackBookmarked {
    final t = currentTrack;
    return t != null && isPathBookmarked(t.path);
  }

  /// Adds or removes the current track from bookmarks. Returns true when the
  /// track is now bookmarked; does nothing when there is no current track.
  bool toggleCurrentTrackBookmark() {
    final t = currentTrack;
    if (t == null) return false;
    final added = HistoryStore.toggleBookmark(
      bookmarks,
      BookmarkEntry(
        path: t.path,
        title: t.title,
        artist: t.artist,
        addedAt: DateTime.now(),
      ),
    );
    _saveBookmarks();
    notifyListeners();
    return added;
  }

  void removeBookmarkAt(int index) {
    if (index < 0 || index >= bookmarks.length) return;
    bookmarks.removeAt(index);
    _saveBookmarks();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Equalizer (real 10-band parametric EQ via SoLoud)
  // ---------------------------------------------------------------------------

  void toggleEqEnabled() {
    eqEnabled = !eqEnabled;
    _saveEq();
    _applyEq();
    notifyListeners();
  }

  void toggleEqAuto() {
    eqAuto = !eqAuto;
    if (eqAuto) {
      _applyAutoPreamp();
      _applyVolume();
    }
    _saveEq();
    notifyListeners();
  }

  void _applyAutoPreamp() {
    final maxBoost = eqBands.fold<double>(0, max);
    preamp = (-maxBoost).clamp(-20.0, 0.0);
  }

  void setBand(int i, double value) {
    if (i < 0 || i >= eqBands.length) return;
    eqBands[i] = value.clamp(-20.0, 20.0);
    eqPresetName = 'Custom';
    if (eqAuto) {
      _applyAutoPreamp();
      _applyVolume();
    }
    _saveEq();
    _applyEq();
    notifyListeners();
  }

  void setPreamp(double value) {
    preamp = value.clamp(-20.0, 20.0);
    eqPresetName = 'Custom';
    _saveEq();
    _applyVolume();
    notifyListeners();
  }

  void applyPreset(String name) {
    final preset = kEqPresets.firstWhere(
      (e) => e.name == name,
      orElse: () => kEqPresets.first,
    );
    _applyEqValues(preset.name, preset.bands, preset.preamp);
  }

  void applyUserPreset(String name) {
    for (final preset in userPresets) {
      if (preset.name == name) {
        _applyEqValues(preset.name, preset.bands, preset.preamp);
        return;
      }
    }
  }

  /// Applies a preset loaded from a Winamp `.eqf` file.
  void applyEqfPreset(EqfPreset preset) {
    _applyEqValues(preset.name, preset.bands, preset.preamp);
  }

  void _applyEqValues(String name, List<double> bands, double preampValue) {
    eqBands = [for (final b in bands) b.clamp(-20.0, 20.0).toDouble()];
    if (eqBands.length != 10) {
      eqBands = List<double>.filled(10, 0);
    }
    preamp = preampValue.clamp(-20.0, 20.0).toDouble();
    if (eqAuto) _applyAutoPreamp();
    eqPresetName = name;
    _saveEq();
    _applyEq();
    _applyVolume();
    notifyListeners();
  }

  /// Saves the current bands and preamp as a named user preset, replacing an
  /// existing user preset with the same name. Returns false for an empty name.
  bool saveUserPreset(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final preset = EqPreset(trimmed, List<double>.from(eqBands), preamp);
    final i = userPresets.indexWhere((p) => p.name == trimmed);
    if (i >= 0) {
      userPresets[i] = preset;
    } else {
      userPresets.add(preset);
    }
    eqPresetName = trimmed;
    _saveUserPresets();
    _saveEq();
    notifyListeners();
    return true;
  }

  void deleteUserPreset(String name) {
    final before = userPresets.length;
    userPresets.removeWhere((p) => p.name == name);
    if (userPresets.length == before) return;
    if (eqPresetName == name) eqPresetName = 'Custom';
    _saveUserPresets();
    _saveEq();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  void _savePlaylist() {
    _prefs.setString(
      'playlist',
      jsonEncode(playlist.map((t) => t.toJson()).toList()),
    );
    _prefs.setInt('currentIndex', currentIndex);
  }

  void _saveEq() {
    _prefs.setDouble('preamp', preamp);
    _prefs.setString('eqBands', jsonEncode(eqBands));
    _prefs.setString('eqPreset', eqPresetName);
    _prefs.setBool('eqEnabled', eqEnabled);
    _prefs.setBool('eqAuto', eqAuto);
  }

  void _saveUserPresets() {
    _prefs.setString(
      'eqUserPresets',
      jsonEncode(userPresets.map((p) => p.toJson()).toList()),
    );
  }

  void _setError(String msg) {
    lastError = msg;
    _errorTimer?.cancel();
    _errorTimer = Timer(const Duration(seconds: 4), () {
      lastError = null;
      if (!_disposed) notifyListeners();
    });
  }

  void _clearError() {
    _errorTimer?.cancel();
    lastError = null;
  }

  void _onOutputDevicesChanged() {
    if (!_disposed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (_appResumed && _engineReady) outputDevices.reconcile();
  }

  /// Re-reads available output devices and reconciles the current choice.
  void refreshOutputDevices() => outputDevices.refreshDevices();

  /// Selects [device] (null = system default). Returns true on success.
  bool selectOutputDevice(OutputDeviceInfo? device) =>
      outputDevices.selectDevice(device);

  @override
  void dispose() {
    _disposed = true;
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
      _observingLifecycle = false;
    }
    outputDevices.removeListener(_onOutputDevicesChanged);
    outputDevices.dispose();
    _playToken++;
    _cancelPendingNext();
    _fadeTimer?.cancel();
    _fadeTimer = null;
    _errorTimer?.cancel();
    _stopPosTimer();
    _soundSub?.cancel();
    _visTimer?.cancel();
    _audioData?.dispose();
    _audioData = null;
    _radioSession?.dispose();
    _radioSession = null;
    _radioStopwatch?.stop();
    _radioStopwatch = null;
    if (_engineReady) unawaited(_stopVoice());
    super.dispose();
  }
}

/// Preloaded/scheduled next-track voice managed by [PlayerController].
class _PendingNext {
  _PendingNext({required this.track});

  final Track track;
  AudioSource? source;
  SoundHandle? handle;
  StreamSubscription<StreamSoundEvent>? sub;
  AudioCancelToken? cancelToken;
  Duration trimStart = Duration.zero;
  Duration trimEnd = Duration.zero;
  Duration contentDuration = Duration.zero;

  /// Absolute engine time at which the scheduled voice starts, once scheduled.
  Duration? scheduledAt;

  /// Absolute engine time at which the outgoing voice ends and this voice
  /// becomes the active track. Equals [scheduledAt] for gapless; for a
  /// crossfade it is the end of the outgoing content window, [fadeDuration]
  /// after [scheduledAt].
  Duration? commitAt;

  /// Whether this pending voice was scheduled as a crossfade (started at
  /// volume 0 and faded in while the outgoing voice fades out).
  bool crossfade = false;

  /// Length of the crossfade volume ramps, when [crossfade] is true.
  Duration fadeDuration = Duration.zero;

  /// Engine time between the scheduling call and [scheduledAt].
  Duration wait = Duration.zero;

  /// Whether a padding-trimming stop was scheduled on [handle].
  bool stopScheduled = false;
  bool cancelled = false;
}

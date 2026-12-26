import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../utils/icy.dart';
import '../utils/stream_url.dart';

/// Connection/playback state of an internet radio stream.
enum RadioState { idle, connecting, buffering, playing, reconnecting, error }

/// Snapshot of the stream session state reported to the player controller.
class RadioStreamStatus {
  final RadioState state;
  final String? message;
  final int attempt;
  final int maxAttempts;
  final Duration? retryIn;

  const RadioStreamStatus(
    this.state, {
    this.message,
    this.attempt = 0,
    this.maxAttempts = 0,
    this.retryIn,
  });

  @override
  String toString() =>
      'RadioStreamStatus($state, attempt: $attempt/$maxAttempts, '
      'message: $message)';
}

/// Tunables for [RadioStreamSession].
class RadioStreamConfig {
  final Duration connectTimeout;
  final Duration stallTimeout;
  final Duration initialBackoff;
  final Duration maxBackoff;
  final int maxRetries;

  /// How long a connection must keep delivering audio before the retry
  /// counter is reset to zero.
  final Duration stableDuration;
  final String userAgent;

  const RadioStreamConfig({
    this.connectTimeout = const Duration(seconds: 15),
    this.stallTimeout = const Duration(seconds: 20),
    this.initialBackoff = const Duration(seconds: 1),
    this.maxBackoff = const Duration(seconds: 30),
    this.maxRetries = 5,
    this.stableDuration = const Duration(seconds: 10),
    this.userAgent = 'amplayer/0.2',
  });
}

/// Exponential reconnect backoff: `initial`, `2*initial`, `4*initial`, ...
/// capped at [max]. [attempt] is 1-based.
Duration radioReconnectDelay(
  int attempt, {
  Duration initial = const Duration(seconds: 1),
  Duration max = const Duration(seconds: 30),
}) {
  final exp = (attempt - 1).clamp(0, 10);
  final ms = initial.inMilliseconds * (1 << exp);
  return Duration(
    milliseconds: ms > max.inMilliseconds ? max.inMilliseconds : ms,
  );
}

/// Manages one HTTP(S) radio stream connection: ICY header handling, metadata
/// stripping, stall detection and reconnect with exponential backoff.
///
/// Audio bytes (with ICY metadata removed) are emitted through [onAudio];
/// the caller feeds them to the audio engine. The session is transport-only
/// and has no dependency on SoLoud, which keeps the state machine testable.
class RadioStreamSession {
  RadioStreamSession({
    required this.onAudio,
    required this.onStatus,
    required this.onMetadata,
    this.onHeaders,
    this.onStreamReset,
    http.Client Function()? clientFactory,
    this.config = const RadioStreamConfig(),
  }) : _clientFactory = clientFactory ?? (() => http.Client());

  final void Function(Uint8List audio) onAudio;
  final void Function(RadioStreamStatus status) onStatus;
  final void Function(IcyMetadata metadata) onMetadata;
  final void Function(IcyHeaders headers)? onHeaders;

  /// Called right before a reconnect attempt opens a new HTTP connection, so
  /// the caller can reset its audio decoder/buffer.
  final void Function()? onStreamReset;

  final http.Client Function() _clientFactory;
  final RadioStreamConfig config;

  String _url = '';
  int _run = 0;
  bool _stopped = true;
  bool _readingPaused = false;
  int _attempt = 0;
  bool _audioStarted = false;
  bool _reconnectScheduled = false;

  http.Client? _client;
  StreamSubscription<List<int>>? _sub;
  IcyMetadataStripper? _stripper;
  Timer? _stallTimer;
  Timer? _retryTimer;
  Timer? _stableTimer;
  Completer<void>? _retryCompleter;

  RadioState _state = RadioState.idle;

  RadioState get state => _state;
  bool get isActive => !_stopped;
  int get attempt => _attempt;

  /// Validates [url] and starts connecting. Replaces any current session.
  void start(String url) {
    stop();
    final validation = validateStreamUrl(url);
    if (!validation.isValid) {
      _state = RadioState.error;
      onStatus(
        RadioStreamStatus(
          RadioState.error,
          message: validation.error ?? 'Invalid stream URL',
          maxAttempts: config.maxRetries,
        ),
      );
      return;
    }
    _url = validation.url!;
    _stopped = false;
    _readingPaused = false;
    _attempt = 0;
    _audioStarted = false;
    _reconnectScheduled = false;
    final run = ++_run;
    _emit(RadioState.connecting, message: 'Connecting...');
    unawaited(_connect(run));
  }

  /// Stops the connection and cancels any pending reconnect. No status event
  /// is emitted.
  void stop() {
    _stopped = true;
    _run++;
    _attempt = 0;
    _audioStarted = false;
    _reconnectScheduled = false;
    _readingPaused = false;
    _cleanupConnection();
    _cancelRetry();
    _stableTimer?.cancel();
    _stableTimer = null;
    _state = RadioState.idle;
  }

  void dispose() => stop();

  /// Suspends reading from the network (user pause or buffer backpressure).
  void pauseReading() {
    if (_readingPaused) return;
    _readingPaused = true;
    _stallTimer?.cancel();
    _stallTimer = null;
    _sub?.pause();
  }

  /// Resumes reading from the network.
  void resumeReading() {
    if (!_readingPaused) return;
    _readingPaused = false;
    _sub?.resume();
    if (_sub != null && _isLive(_run)) _resetStallTimer(_run);
  }

  /// Drops the current connection and reconnects (used when the audio buffer
  /// overflows or the decoder needs a fresh stream).
  void forceReconnect() {
    if (_stopped) return;
    unawaited(_scheduleReconnect(_run, 'Stream interrupted'));
  }

  bool _isLive(int run) => !_stopped && run == _run;

  void _emit(RadioState state, {String? message, Duration? retryIn}) {
    _state = state;
    onStatus(
      RadioStreamStatus(
        state,
        message: message,
        attempt: _attempt,
        maxAttempts: config.maxRetries,
        retryIn: retryIn,
      ),
    );
  }

  Future<void> _connect(int run) async {
    if (!_isLive(run)) return;
    _cleanupConnection();
    _reconnectScheduled = false;
    final reconnecting = _attempt > 0;
    _emit(
      RadioState.connecting,
      message: reconnecting
          ? 'Reconnecting (attempt $_attempt/${config.maxRetries})...'
          : 'Connecting...',
    );

    final client = _clientFactory();
    _client = client;
    http.StreamedResponse response;
    try {
      final request = http.Request('GET', Uri.parse(_url))
        ..headers.addAll({
          'Icy-MetaData': '1',
          'User-Agent': config.userAgent,
          'Accept': '*/*',
        })
        ..followRedirects = true;
      response = await client.send(request).timeout(config.connectTimeout);
    } on TimeoutException {
      _onConnectionFailure(run, 'Connection timed out');
      return;
    } catch (e) {
      _onConnectionFailure(run, 'Connection failed: ${_describeError(e)}');
      return;
    }
    if (!_isLive(run)) {
      _disposeResponse(response, client);
      return;
    }

    if (response.statusCode != 200) {
      final code = response.statusCode;
      _disposeResponse(response, client);
      if (identical(_client, client)) _client = null;
      if (code >= 500 || code == 408 || code == 429) {
        unawaited(_scheduleReconnect(run, 'Server error (HTTP $code)'));
      } else {
        _fail(run, 'Stream unavailable (HTTP $code)');
      }
      return;
    }

    final headers = IcyHeaders.fromHttpHeaders(response.headers);
    _stripper = IcyMetadataStripper(metaInt: headers.metaInt);
    onHeaders?.call(headers);
    if (!_isLive(run)) {
      _disposeResponse(response, client);
      return;
    }

    _emit(RadioState.buffering);
    _sub = response.stream.listen(
      (chunk) => _onChunk(run, chunk),
      onError: (Object error) {
        if (_isLive(run)) {
          unawaited(
            _scheduleReconnect(
              run,
              'Connection lost: ${_describeError(error)}',
            ),
          );
        }
      },
      onDone: () {
        if (_isLive(run)) {
          unawaited(_scheduleReconnect(run, 'Stream ended'));
        }
      },
      cancelOnError: true,
    );
    if (_readingPaused) {
      _sub?.pause();
    } else {
      _resetStallTimer(run);
    }
  }

  void _onChunk(int run, List<int> chunk) {
    if (!_isLive(run)) return;
    if (!_readingPaused) _resetStallTimer(run);
    final stripper = _stripper;
    if (stripper == null) return;
    final result = stripper.add(chunk);
    for (final meta in result.metadata) {
      if (!meta.isEmpty) onMetadata(meta);
    }
    if (result.audio.isNotEmpty) {
      if (!_audioStarted && _isLive(run)) {
        _audioStarted = true;
        _emit(RadioState.playing);
        _stableTimer?.cancel();
        _stableTimer = Timer(config.stableDuration, () {
          if (_isLive(run)) _attempt = 0;
        });
      }
      onAudio(result.audio);
    }
  }

  void _resetStallTimer(int run) {
    if (_readingPaused) return;
    _stallTimer?.cancel();
    _stallTimer = Timer(config.stallTimeout, () {
      if (_isLive(run)) {
        unawaited(_scheduleReconnect(run, 'Stream timed out'));
      }
    });
  }

  void _onConnectionFailure(int run, String message) {
    if (!_isLive(run)) return;
    unawaited(_scheduleReconnect(run, message));
  }

  Future<void> _scheduleReconnect(int run, String message) async {
    if (!_isLive(run) || _reconnectScheduled) return;
    _reconnectScheduled = true;
    _cleanupConnection();
    _stableTimer?.cancel();
    _stableTimer = null;
    _audioStarted = false;

    if (_attempt >= config.maxRetries) {
      _fail(run, message);
      return;
    }
    _attempt++;
    final delay = radioReconnectDelay(
      _attempt,
      initial: config.initialBackoff,
      max: config.maxBackoff,
    );
    _emit(
      RadioState.reconnecting,
      message:
          'Reconnecting in ${_formatDelay(delay)} '
          '(attempt $_attempt/${config.maxRetries})',
      retryIn: delay,
    );
    final completer = Completer<void>();
    _retryCompleter = completer;
    _retryTimer = Timer(delay, () {
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future;
    if (!identical(_retryCompleter, completer)) return;
    _retryCompleter = null;
    _retryTimer = null;
    if (!_isLive(run)) return;
    _reconnectScheduled = false;
    onStreamReset?.call();
    unawaited(_connect(run));
  }

  void _fail(int run, String message) {
    if (!_isLive(run)) return;
    _cleanupConnection();
    _cancelRetry();
    _stableTimer?.cancel();
    _stableTimer = null;
    _stopped = true;
    _reconnectScheduled = false;
    _state = RadioState.error;
    onStatus(
      RadioStreamStatus(
        RadioState.error,
        message: message,
        attempt: _attempt,
        maxAttempts: config.maxRetries,
      ),
    );
  }

  void _cleanupConnection() {
    _stallTimer?.cancel();
    _stallTimer = null;
    final sub = _sub;
    _sub = null;
    if (sub != null) unawaited(sub.cancel());
    _stripper = null;
    final client = _client;
    _client = null;
    client?.close();
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    final completer = _retryCompleter;
    _retryCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  void _disposeResponse(http.StreamedResponse response, http.Client client) {
    unawaited(response.stream.drain<void>().catchError((_) {}));
    client.close();
  }

  static String _formatDelay(Duration d) {
    if (d.inMilliseconds >= 1000) {
      return '${(d.inMilliseconds / 1000).ceil()}s';
    }
    return '${d.inMilliseconds}ms';
  }

  static String _describeError(Object error) {
    var text = error.toString();
    text = text.replaceFirst(RegExp(r'^\w*Exception:?\s*'), '');
    return text.isEmpty ? 'Unknown error' : text;
  }
}

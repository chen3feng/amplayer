import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Immutable snapshot of an OS playback device.
///
/// Decoupled from flutter_soloud's [PlaybackDevice] so the selection and
/// hot-switch logic can be unit tested without a real audio engine.
@immutable
class OutputDeviceInfo {
  const OutputDeviceInfo({
    required this.id,
    required this.name,
    required this.isDefault,
  });

  final int id;
  final String name;
  final bool isDefault;

  /// Identity used for de-duplicating retries: device IDs can change across
  /// restarts / reconnects, so both id and name are part of it.
  String get key => '$id:$name';

  @override
  bool operator ==(Object other) =>
      other is OutputDeviceInfo &&
      other.id == id &&
      other.name == name &&
      other.isDefault == isDefault;

  @override
  int get hashCode => Object.hash(id, name, isDefault);

  @override
  String toString() =>
      'OutputDeviceInfo(id: $id, name: $name, default: $isDefault)';
}

/// Minimal audio-engine surface needed to choose an output device.
abstract class OutputDeviceBackend {
  /// Whether the audio engine is initialized and can switch devices.
  bool get isInitialized;

  /// Returns the devices currently reported by the OS.
  List<OutputDeviceInfo> listDevices();

  /// Initializes the audio engine, optionally on [device] (null = system
  /// default).
  Future<void> init({OutputDeviceInfo? device});

  /// Switches the running engine to [device], or the system default when null.
  void changeDevice(OutputDeviceInfo? device);
}

/// [OutputDeviceBackend] backed by the real flutter_soloud engine.
class SoLoudOutputDeviceBackend implements OutputDeviceBackend {
  const SoLoudOutputDeviceBackend({this.bufferSize = 1024});

  /// Engine buffer size; matches the controller's previous init setting.
  final int bufferSize;

  SoLoud get _soloud => SoLoud.instance;

  @override
  bool get isInitialized => _soloud.isInitialized;

  @override
  List<OutputDeviceInfo> listDevices() => [
    for (final d in _soloud.listPlaybackDevices())
      OutputDeviceInfo(id: d.id, name: d.name, isDefault: d.isDefault),
  ];

  /// Resolves a snapshot back to a live [PlaybackDevice] (whose constructor
  /// is internal to flutter_soloud). Matches by id+name, then name, then id.
  PlaybackDevice? _resolve(OutputDeviceInfo device) {
    final live = _soloud.listPlaybackDevices();
    for (final d in live) {
      if (d.id == device.id && d.name == device.name) return d;
    }
    for (final d in live) {
      if (d.name == device.name) return d;
    }
    for (final d in live) {
      if (d.id == device.id) return d;
    }
    return null;
  }

  @override
  Future<void> init({OutputDeviceInfo? device}) async {
    PlaybackDevice? live;
    if (device != null) {
      live = _resolve(device);
      if (live == null) {
        throw StateError('Output device "${device.name}" is not available');
      }
    }
    // A 1024-sample buffer gives the FFT visualizer finer time resolution.
    await _soloud.init(bufferSize: bufferSize, device: live);
  }

  @override
  void changeDevice(OutputDeviceInfo? device) {
    if (device == null) {
      _soloud.changeDevice();
      return;
    }
    final live = _resolve(device);
    if (live == null) {
      throw StateError('Output device "${device.name}" is not available');
    }
    _soloud.changeDevice(newDevice: live);
  }
}

/// Backend used when audio is not bound (widget tests, previews).
class NoopOutputDeviceBackend implements OutputDeviceBackend {
  const NoopOutputDeviceBackend();

  @override
  bool get isInitialized => false;

  @override
  List<OutputDeviceInfo> listDevices() => const [];

  @override
  Future<void> init({OutputDeviceInfo? device}) async {}

  @override
  void changeDevice(OutputDeviceInfo? device) {}
}

OutputDeviceInfo _pickById(List<OutputDeviceInfo> candidates, int? id) {
  if (id != null) {
    for (final d in candidates) {
      if (d.id == id) return d;
    }
  }
  return candidates.first;
}

/// Matches a persisted preference against the currently available devices.
///
/// Names are the stable key across restarts (device IDs may change); the saved
/// ID is only a tie-breaker when several devices share a name. Matching falls
/// back to a trimmed, case-insensitive name comparison.
OutputDeviceInfo? findPreferredDevice(
  List<OutputDeviceInfo> devices, {
  String? preferredName,
  int? preferredId,
}) {
  if (preferredName == null || preferredName.trim().isEmpty) return null;
  final exact = devices.where((d) => d.name == preferredName).toList();
  if (exact.isNotEmpty) return _pickById(exact, preferredId);
  final normalized = preferredName.trim().toLowerCase();
  final folded = devices
      .where((d) => d.name.trim().toLowerCase() == normalized)
      .toList();
  if (folded.isEmpty) return null;
  return _pickById(folded, preferredId);
}

/// Owns output-device selection, persistence and hot-switch fallback.
///
/// [preferredName] is the user's persisted intent (null = follow the system
/// default). [activeDevice] / [usingFallback] describe what is actually
/// playing. When the preferred device disappears, playback falls back to the
/// system default while the preference is kept; when the device returns,
/// [reconcile] switches back automatically and refreshes the stored ID.
class OutputDeviceManager extends ChangeNotifier {
  OutputDeviceManager(
    this._prefs,
    this._backend, {
    this.pollInterval = const Duration(seconds: 2),
  }) {
    preferredName = _prefs.getString(preferredNameKey);
    preferredId = _prefs.getInt(preferredIdKey);
  }

  static const String preferredNameKey = 'outputDeviceName';
  static const String preferredIdKey = 'outputDeviceId';

  final SharedPreferences _prefs;
  final OutputDeviceBackend _backend;

  /// Interval used by [startMonitoring].
  final Duration pollInterval;

  /// Persisted user choice; null means follow the OS default device.
  String? preferredName;

  /// Last known ID of the preferred device (updated when it reconnects).
  int? preferredId;

  /// Devices reported by the OS, newest snapshot first.
  List<OutputDeviceInfo> devices = const [];

  /// Device currently receiving audio (the OS default when [usingFallback]).
  OutputDeviceInfo? activeDevice;

  /// True while the preferred device is unavailable and the system default is
  /// used instead.
  bool usingFallback = false;

  /// Last user-visible failure (e.g. switching to a device failed).
  String? error;

  String? _failedSwitchKey;
  bool _defaultSwitchFailed = false;
  Timer? _monitorTimer;
  bool Function()? _isActive;
  bool _disposed = false;

  bool get isMonitoring => _monitorTimer != null;

  /// The device the OS currently marks as default, if reported.
  OutputDeviceInfo? get systemDefaultDevice {
    for (final d in devices) {
      if (d.isDefault) return d;
    }
    return null;
  }

  /// Human-readable name of the route currently receiving audio.
  String get activeLabel {
    if (preferredName == null || usingFallback) {
      return systemDefaultDevice?.name ?? 'System default';
    }
    return activeDevice?.name ?? preferredName ?? 'System default';
  }

  /// A user-visible state message, or null when everything is nominal.
  String? get notice {
    if (error != null) return error;
    if (usingFallback && preferredName != null) {
      return '"$preferredName" unavailable — using system default';
    }
    return null;
  }

  void _persistPreference() {
    if (preferredName == null) {
      _prefs.remove(preferredNameKey);
      _prefs.remove(preferredIdKey);
      return;
    }
    _prefs.setString(preferredNameKey, preferredName!);
    if (preferredId != null) {
      _prefs.setInt(preferredIdKey, preferredId!);
    } else {
      _prefs.remove(preferredIdKey);
    }
  }

  List<OutputDeviceInfo> _queryDevices() {
    try {
      return _backend.listDevices();
    } catch (e) {
      debugPrint('Output device list error: $e');
      return devices;
    }
  }

  String _describeError(Object e) {
    final text = e.toString();
    return text.length > 160 ? '${text.substring(0, 157)}...' : text;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Initializes the engine on the preferred device when present, otherwise
  /// on the system default. If opening the preferred device fails, the engine
  /// is initialized on the default instead and [error] is set.
  Future<void> initializeEngine() async {
    final available = _queryDevices();
    devices = available;
    OutputDeviceInfo? match;
    if (preferredName != null) {
      match = findPreferredDevice(
        available,
        preferredName: preferredName,
        preferredId: preferredId,
      );
    }
    var fallback = preferredName != null && match == null;
    try {
      await _backend.init(device: match);
    } catch (e) {
      if (match == null) rethrow;
      error = 'Could not open "${match.name}": ${_describeError(e)}';
      await _backend.init(device: null);
      match = null;
      fallback = true;
    }
    if (match != null) {
      if (match.id != preferredId) {
        preferredId = match.id;
        _persistPreference();
      }
      activeDevice = match;
      usingFallback = false;
      _failedSwitchKey = null;
    } else {
      activeDevice = systemDefaultDevice;
      usingFallback = fallback;
    }
    _notify();
  }

  /// Re-reads the device list (e.g. when the device menu opens) and
  /// reconciles the current preference with it.
  void refreshDevices() {
    if (_disposed) return;
    devices = _queryDevices();
    _reconcile();
    _notify();
  }

  /// Polls the OS device list once and applies fallback/return transitions.
  void reconcile() {
    if (_disposed) return;
    if (!_backend.isInitialized) return;
    devices = _queryDevices();
    _reconcile();
    _notify();
  }

  void _activateDefault({bool clearErrorOnSuccess = false}) {
    try {
      _backend.changeDevice(null);
      _defaultSwitchFailed = false;
      if (clearErrorOnSuccess) error = null;
    } catch (e) {
      _defaultSwitchFailed = true;
      error ??= 'Could not switch to system default: ${_describeError(e)}';
    }
    activeDevice = systemDefaultDevice;
  }

  bool _trySwitch(OutputDeviceInfo device) {
    try {
      _backend.changeDevice(device);
      return true;
    } catch (e) {
      error = 'Could not switch to "${device.name}": ${_describeError(e)}';
      return false;
    }
  }

  void _reconcile() {
    if (!_backend.isInitialized) return;
    if (preferredName == null) {
      _failedSwitchKey = null;
      if (_defaultSwitchFailed) {
        _defaultSwitchFailed = false;
        _activateDefault(clearErrorOnSuccess: true);
      } else {
        activeDevice = systemDefaultDevice;
      }
      return;
    }
    final match = findPreferredDevice(
      devices,
      preferredName: preferredName,
      preferredId: preferredId,
    );
    if (match == null) {
      // Preferred device disappeared: fall back to the system default once,
      // keeping the persisted preference so it reconnects later.
      if (!usingFallback) {
        error = null;
        _failedSwitchKey = null;
        _activateDefault();
        usingFallback = true;
      } else {
        activeDevice = systemDefaultDevice;
      }
      return;
    }
    // Device IDs may change across reconnects; refresh the saved hint.
    if (match.id != preferredId) {
      preferredId = match.id;
      _persistPreference();
    }
    if (!usingFallback && activeDevice == match && error == null) {
      _failedSwitchKey = null;
      return;
    }
    // Do not retry a failing switch on every poll tick while the same device
    // stays present; a reconnect (new ID) or disappearance clears this.
    if (_failedSwitchKey == match.key) return;
    if (_trySwitch(match)) {
      activeDevice = match;
      usingFallback = false;
      error = null;
      _failedSwitchKey = null;
    } else {
      _failedSwitchKey = match.key;
      usingFallback = true;
      _activateDefault();
    }
  }

  /// Selects [device], or the system default when null.
  ///
  /// Returns true when the switch succeeded. On failure the system default is
  /// restored and [error] is set. If the device merely vanished between the
  /// list refresh and the switch, the preference is kept so it can reconnect
  /// automatically.
  bool selectDevice(OutputDeviceInfo? device) {
    if (_disposed) return false;
    if (!_backend.isInitialized) {
      error = 'Audio engine is not ready';
      _notify();
      return false;
    }
    devices = _queryDevices();
    if (device == null) {
      preferredName = null;
      preferredId = null;
      _persistPreference();
      _failedSwitchKey = null;
      try {
        _backend.changeDevice(null);
        activeDevice = systemDefaultDevice;
        usingFallback = false;
        error = null;
        _defaultSwitchFailed = false;
        _notify();
        return true;
      } catch (e) {
        error = 'Could not switch to system default: ${_describeError(e)}';
        _defaultSwitchFailed = true;
        _notify();
        return false;
      }
    }
    var chosen = device;
    for (final d in devices) {
      if (d.id == device.id && d.name == device.name) {
        chosen = d;
        break;
      }
    }
    preferredName = chosen.name;
    preferredId = chosen.id;
    _persistPreference();
    _failedSwitchKey = null;
    if (_trySwitch(chosen)) {
      activeDevice = chosen;
      usingFallback = false;
      error = null;
      _notify();
      return true;
    }
    final live = _queryDevices();
    devices = live;
    final stillPresent =
        findPreferredDevice(
          live,
          preferredName: preferredName,
          preferredId: preferredId,
        ) !=
        null;
    if (stillPresent) {
      // The device exists but could not be started: revert to the system
      // default so the broken route is not retried on every launch.
      preferredName = null;
      preferredId = null;
      _persistPreference();
      usingFallback = false;
    } else {
      // Raced with an unplug: keep the preference for automatic reconnect.
      usingFallback = true;
    }
    _activateDefault();
    _notify();
    return false;
  }

  /// Starts polling for device changes while [isActive] returns true.
  ///
  /// flutter_soloud does not expose a device-change callback, so this is a
  /// lightweight periodic check. [stopMonitoring] / [dispose] cancel the timer.
  void startMonitoring({Duration? interval, bool Function()? isActive}) {
    if (_disposed) return;
    stopMonitoring();
    _isActive = isActive ?? () => true;
    _monitorTimer = Timer.periodic(interval ?? pollInterval, (_) {
      if (_disposed) return;
      if (!(_isActive?.call() ?? true)) return;
      reconcile();
    });
  }

  void stopMonitoring() {
    _monitorTimer?.cancel();
    _monitorTimer = null;
    _isActive = null;
  }

  @override
  void dispose() {
    _disposed = true;
    stopMonitoring();
    super.dispose();
  }
}

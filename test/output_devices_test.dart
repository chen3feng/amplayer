import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/services/output_devices.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/widgets/output_device_dialog.dart';

const _speakers = OutputDeviceInfo(id: 1, name: 'Speakers', isDefault: true);
const _usb = OutputDeviceInfo(id: 5, name: 'USB DAC', isDefault: false);

/// In-memory [OutputDeviceBackend] that records calls and can simulate
/// failures and hot-plug events.
class FakeOutputBackend implements OutputDeviceBackend {
  FakeOutputBackend({
    List<OutputDeviceInfo> devices = const [],
    this.initialized = true,
  }) : devices = List.of(devices);

  List<OutputDeviceInfo> devices;
  bool initialized;

  final List<OutputDeviceInfo?> initCalls = [];
  final List<OutputDeviceInfo?> switchCalls = [];
  final Set<String> failSwitchNames = {};
  bool failDefaultSwitch = false;

  @override
  bool get isInitialized => initialized;

  @override
  List<OutputDeviceInfo> listDevices() => List.of(devices);

  @override
  Future<void> init({OutputDeviceInfo? device}) async {
    initCalls.add(device);
    if (device != null && failSwitchNames.contains(device.name)) {
      throw StateError('cannot open ${device.name}');
    }
    initialized = true;
  }

  @override
  void changeDevice(OutputDeviceInfo? device) {
    switchCalls.add(device);
    if (device == null) {
      if (failDefaultSwitch) throw StateError('default failed');
      return;
    }
    if (failSwitchNames.contains(device.name)) {
      throw StateError('cannot switch to ${device.name}');
    }
    final present = devices.any(
      (d) => d.name == device.name && d.id == device.id,
    );
    if (!present) {
      throw StateError('${device.name} not found');
    }
  }
}

Future<SharedPreferences> _prefs([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  group('findPreferredDevice', () {
    test('matches by name even when the device ID changed', () {
      final match = findPreferredDevice(
        [
          _speakers,
          const OutputDeviceInfo(id: 9, name: 'USB DAC', isDefault: false),
        ],
        preferredName: 'USB DAC',
        preferredId: 5,
      );
      expect(match?.id, 9);
      expect(match?.name, 'USB DAC');
    });

    test('prefers the saved ID when names collide', () {
      const a = OutputDeviceInfo(id: 2, name: 'Speakers', isDefault: false);
      const b = OutputDeviceInfo(id: 3, name: 'Speakers', isDefault: false);
      final match = findPreferredDevice(
        [a, b],
        preferredName: 'Speakers',
        preferredId: 3,
      );
      expect(match, b);
    });

    test('falls back to a case-insensitive trimmed name match', () {
      final match = findPreferredDevice(
        [_speakers],
        preferredName: '  speakers ',
        preferredId: 42,
      );
      expect(match, _speakers);
    });

    test('returns null when the preferred device is absent', () {
      expect(
        findPreferredDevice(
          [_speakers],
          preferredName: 'USB DAC',
          preferredId: 5,
        ),
        isNull,
      );
      expect(findPreferredDevice([_speakers], preferredName: null), isNull);
    });
  });

  test('selection persists and reconnects by name when ID changes', () async {
    final prefs = await _prefs();
    final backend = FakeOutputBackend(devices: [_speakers, _usb]);
    final m = OutputDeviceManager(prefs, backend);
    await m.initializeEngine();
    expect(backend.initCalls.single, isNull);
    expect(m.activeDevice, _speakers);
    expect(m.usingFallback, isFalse);

    expect(m.selectDevice(_usb), isTrue);
    expect(prefs.getString(OutputDeviceManager.preferredNameKey), 'USB DAC');
    expect(prefs.getInt(OutputDeviceManager.preferredIdKey), 5);
    expect(m.activeDevice, _usb);
    m.dispose();

    // Restart: same device name, new OS-assigned ID.
    const usbNewId = OutputDeviceInfo(id: 9, name: 'USB DAC', isDefault: false);
    final backend2 = FakeOutputBackend(devices: [_speakers, usbNewId]);
    final m2 = OutputDeviceManager(prefs, backend2);
    await m2.initializeEngine();
    expect(backend2.initCalls.single, usbNewId);
    expect(m2.activeDevice, usbNewId);
    expect(m2.usingFallback, isFalse);
    expect(prefs.getInt(OutputDeviceManager.preferredIdKey), 9);
    m2.dispose();
  });

  test('init falls back to default when the saved device is missing', () async {
    final prefs = await _prefs({
      OutputDeviceManager.preferredNameKey: 'USB DAC',
      OutputDeviceManager.preferredIdKey: 5,
    });
    final backend = FakeOutputBackend(devices: [_speakers]);
    final m = OutputDeviceManager(prefs, backend);
    await m.initializeEngine();
    expect(backend.initCalls.single, isNull);
    expect(m.activeDevice, _speakers);
    expect(m.usingFallback, isTrue);
    expect(m.preferredName, 'USB DAC');
    expect(m.notice, contains('USB DAC'));
    expect(m.notice, contains('system default'));
    expect(prefs.getString(OutputDeviceManager.preferredNameKey), 'USB DAC');
    m.dispose();
  });

  test(
    'init falls back to default when opening the saved device fails',
    () async {
      final prefs = await _prefs({
        OutputDeviceManager.preferredNameKey: 'USB DAC',
        OutputDeviceManager.preferredIdKey: 5,
      });
      final backend = FakeOutputBackend(devices: [_speakers, _usb])
        ..failSwitchNames.add('USB DAC');
      final m = OutputDeviceManager(prefs, backend);
      await m.initializeEngine();
      expect(backend.initCalls.length, 2);
      expect(backend.initCalls.first, _usb);
      expect(backend.initCalls.last, isNull);
      expect(m.activeDevice, _speakers);
      expect(m.usingFallback, isTrue);
      expect(m.error, contains('USB DAC'));
      m.dispose();
    },
  );

  test(
    'hot-switch falls back when device disappears and returns later',
    () async {
      final prefs = await _prefs();
      final backend = FakeOutputBackend(devices: [_speakers, _usb]);
      final m = OutputDeviceManager(prefs, backend);
      await m.initializeEngine();
      expect(m.selectDevice(_usb), isTrue);
      backend.switchCalls.clear();

      // Unplug.
      backend.devices = [_speakers];
      m.reconcile();
      expect(backend.switchCalls, [null]);
      expect(m.usingFallback, isTrue);
      expect(m.activeDevice, _speakers);
      expect(m.preferredName, 'USB DAC');
      expect(m.notice, contains('USB DAC'));

      // Still missing: no redundant switch calls.
      m.reconcile();
      expect(backend.switchCalls, [null]);

      // Reconnect with a new ID: switch back automatically and refresh the ID.
      const usbNewId = OutputDeviceInfo(
        id: 9,
        name: 'USB DAC',
        isDefault: false,
      );
      backend.devices = [_speakers, usbNewId];
      m.reconcile();
      expect(backend.switchCalls.last, usbNewId);
      expect(m.usingFallback, isFalse);
      expect(m.activeDevice, usbNewId);
      expect(m.notice, isNull);
      expect(prefs.getInt(OutputDeviceManager.preferredIdKey), 9);

      // Stable state: no more switch calls.
      m.reconcile();
      expect(backend.switchCalls.length, 2);
      m.dispose();
    },
  );

  test(
    'failed explicit switch falls back to default and reverts preference',
    () async {
      final prefs = await _prefs();
      final backend = FakeOutputBackend(devices: [_speakers, _usb])
        ..failSwitchNames.add('USB DAC');
      final m = OutputDeviceManager(prefs, backend);
      await m.initializeEngine();

      expect(m.selectDevice(_usb), isFalse);
      expect(m.error, contains('Could not switch to "USB DAC"'));
      expect(m.notice, contains('Could not switch'));
      expect(backend.switchCalls.last, isNull);
      expect(m.activeDevice, _speakers);
      expect(m.usingFallback, isFalse);
      expect(m.preferredName, isNull);
      expect(prefs.getString(OutputDeviceManager.preferredNameKey), isNull);
      m.dispose();
    },
  );

  test('selection racing with unplug keeps preference for reconnect', () async {
    final prefs = await _prefs();
    final backend = FakeOutputBackend(devices: [_speakers, _usb]);
    final m = OutputDeviceManager(prefs, backend);
    await m.initializeEngine();

    // The device vanishes after the menu was built but before selection.
    backend.devices = [_speakers];
    expect(m.selectDevice(_usb), isFalse);
    expect(m.error, contains('Could not switch'));
    expect(backend.switchCalls.last, isNull);
    expect(m.usingFallback, isTrue);
    expect(m.preferredName, 'USB DAC');
    expect(prefs.getString(OutputDeviceManager.preferredNameKey), 'USB DAC');

    const usbNewId = OutputDeviceInfo(id: 9, name: 'USB DAC', isDefault: false);
    backend.devices = [_speakers, usbNewId];
    m.reconcile();
    expect(m.usingFallback, isFalse);
    expect(m.activeDevice, usbNewId);
    expect(m.error, isNull);
    m.dispose();
  });

  test('selecting system default clears the persisted preference', () async {
    final prefs = await _prefs();
    final backend = FakeOutputBackend(devices: [_speakers, _usb]);
    final m = OutputDeviceManager(prefs, backend);
    await m.initializeEngine();
    expect(m.selectDevice(_usb), isTrue);
    expect(m.selectDevice(null), isTrue);
    expect(prefs.getString(OutputDeviceManager.preferredNameKey), isNull);
    expect(prefs.getInt(OutputDeviceManager.preferredIdKey), isNull);
    expect(m.preferredName, isNull);
    expect(m.activeDevice, _speakers);
    expect(m.usingFallback, isFalse);
    expect(backend.switchCalls.last, isNull);
    m.dispose();
  });

  test(
    'failed hot-switch does not retry every tick until device changes',
    () async {
      final prefs = await _prefs({
        OutputDeviceManager.preferredNameKey: 'USB DAC',
        OutputDeviceManager.preferredIdKey: 5,
      });
      final backend = FakeOutputBackend(devices: [_speakers, _usb]);
      final m = OutputDeviceManager(prefs, backend);
      await m.initializeEngine();
      expect(m.activeDevice, _usb);
      backend.switchCalls.clear();

      // Unplug, then replug a device that fails to start.
      backend.devices = [_speakers];
      m.reconcile();
      expect(m.usingFallback, isTrue);
      expect(backend.switchCalls, [null]);

      backend.failSwitchNames.add('USB DAC');
      backend.devices = [_speakers, _usb];
      m.reconcile();
      expect(m.usingFallback, isTrue);
      expect(m.error, contains('Could not switch to "USB DAC"'));
      expect(m.activeDevice, _speakers);
      expect(backend.switchCalls.length, 3); // failed usb + default fallback

      // Same failing device stays present: no retry storm.
      m.reconcile();
      m.reconcile();
      expect(backend.switchCalls.length, 3);

      // Device reconnects with a new ID and now succeeds.
      backend.failSwitchNames.clear();
      const usbNewId = OutputDeviceInfo(
        id: 11,
        name: 'USB DAC',
        isDefault: false,
      );
      backend.devices = [_speakers, usbNewId];
      m.reconcile();
      expect(m.usingFallback, isFalse);
      expect(m.activeDevice, usbNewId);
      expect(m.error, isNull);
      m.dispose();
    },
  );

  test('single-device (Android) platforms handle default-only lists', () async {
    final prefs = await _prefs();
    final backend = FakeOutputBackend(devices: [_speakers]);
    final m = OutputDeviceManager(prefs, backend);
    await m.initializeEngine();
    expect(backend.initCalls.single, isNull);
    expect(m.activeDevice, _speakers);
    expect(m.usingFallback, isFalse);
    expect(m.notice, isNull);

    m.refreshDevices();
    expect(m.activeDevice, _speakers);
    expect(backend.switchCalls, isEmpty);

    expect(m.selectDevice(_speakers), isTrue);
    expect(m.selectDevice(null), isTrue);
    expect(m.preferredName, isNull);
    expect(m.activeDevice, _speakers);
    m.dispose();
  });

  test('missing preference on a single-device platform stays quiet', () async {
    final prefs = await _prefs({
      OutputDeviceManager.preferredNameKey: 'Bluetooth',
      OutputDeviceManager.preferredIdKey: 7,
    });
    final backend = FakeOutputBackend(devices: [_speakers]);
    final m = OutputDeviceManager(prefs, backend);
    await m.initializeEngine();
    expect(m.activeDevice, _speakers);
    expect(m.usingFallback, isTrue);
    m.reconcile();
    expect(backend.switchCalls, isEmpty);
    m.dispose();
  });

  test('monitoring polls only while active and stops on dispose', () async {
    final prefs = await _prefs({
      OutputDeviceManager.preferredNameKey: 'USB DAC',
      OutputDeviceManager.preferredIdKey: 5,
    });
    final backend = FakeOutputBackend(devices: [_speakers, _usb]);
    final m = OutputDeviceManager(prefs, backend);
    await m.initializeEngine();
    expect(m.activeDevice, _usb);
    backend.switchCalls.clear();

    var active = false;
    m.startMonitoring(
      interval: const Duration(milliseconds: 15),
      isActive: () => active,
    );
    expect(m.isMonitoring, isTrue);

    backend.devices = [_speakers];
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(m.usingFallback, isFalse, reason: 'inactive: should not poll');

    active = true;
    await Future<void>.delayed(const Duration(milliseconds: 90));
    expect(m.usingFallback, isTrue);
    expect(backend.switchCalls, [null]);

    m.dispose();
    expect(m.isMonitoring, isFalse);
    final callsAfterDispose = backend.switchCalls.length;
    backend.devices = [_speakers, _usb];
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(backend.switchCalls.length, callsAfterDispose);
  });

  testWidgets('Output Device dialog lists devices and persists selection', (
    tester,
  ) async {
    final prefs = await _prefs();
    final backend = FakeOutputBackend(devices: [_speakers, _usb]);
    final c = PlayerController(
      prefs,
      bindAudio: false,
      outputDeviceBackend: backend,
    );
    await c.outputDevices.initializeEngine();
    addTearDown(c.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showOutputDeviceDialog(ctx, c),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('OUTPUT DEVICE'), findsOneWidget);
    expect(find.text('System default'), findsOneWidget);
    expect(find.text('USB DAC'), findsOneWidget);

    await tester.tap(find.text('USB DAC'));
    await tester.pumpAndSettle();
    expect(find.text('OUTPUT DEVICE'), findsNothing);
    expect(prefs.getString(OutputDeviceManager.preferredNameKey), 'USB DAC');
    expect(c.outputDevices.activeDevice, _usb);
  });

  testWidgets('Output Device dialog shows switch failures and stays open', (
    tester,
  ) async {
    final prefs = await _prefs();
    final backend = FakeOutputBackend(devices: [_speakers, _usb])
      ..failSwitchNames.add('USB DAC');
    final c = PlayerController(
      prefs,
      bindAudio: false,
      outputDeviceBackend: backend,
    );
    await c.outputDevices.initializeEngine();
    addTearDown(c.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => showOutputDeviceDialog(ctx, c),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('USB DAC'));
    await tester.pumpAndSettle();

    expect(find.text('OUTPUT DEVICE'), findsOneWidget);
    expect(
      find.textContaining('Could not switch to "USB DAC"'),
      findsOneWidget,
    );
    expect(c.outputDevices.activeDevice, _speakers);
    expect(c.outputDevices.preferredName, isNull);
  });
}

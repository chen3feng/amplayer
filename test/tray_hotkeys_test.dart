import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/models/track.dart';
import 'package:amplayer/services/global_hotkeys.dart';
import 'package:amplayer/services/tray_controller.dart';
import 'package:amplayer/state/player_controller.dart';

class _FakeTrayPlatform implements TrayPlatform {
  final List<String> calls = [];
  final List<List<TrayMenuItemModel>> menus = [];
  final List<String> tooltips = [];
  ValueChanged<TrayAction>? onAction;
  VoidCallback? onActivate;
  bool failSetMenu = false;
  bool destroyed = false;

  @override
  Future<void> initialize({
    required String iconAsset,
    required String windowsIconAsset,
    required ValueChanged<TrayAction> onAction,
    required VoidCallback onActivate,
  }) async {
    calls.add('initialize:$iconAsset|$windowsIconAsset');
    this.onAction = onAction;
    this.onActivate = onActivate;
  }

  @override
  Future<void> setMenu(List<TrayMenuItemModel> items) async {
    calls.add('setMenu');
    if (failSetMenu) throw StateError('no tray');
    menus.add(items);
  }

  @override
  Future<void> setTooltip(String tooltip) async {
    calls.add('setTooltip');
    tooltips.add(tooltip);
  }

  @override
  Future<void> destroy() async {
    calls.add('destroy');
    destroyed = true;
  }
}

class _FakeWindow implements WindowVisibility {
  bool visible = true;
  int showCalls = 0;
  int hideCalls = 0;

  @override
  Future<bool> isVisible() async => visible;

  @override
  Future<void> show() async {
    showCalls++;
    visible = true;
  }

  @override
  Future<void> hide() async {
    hideCalls++;
    visible = false;
  }
}

class _RecordingController extends PlayerController {
  _RecordingController(super.prefs) : super(bindAudio: false);

  final List<String> actions = [];

  @override
  Future<void> togglePlay() async {
    actions.add('togglePlay');
  }

  @override
  Future<void> previous() async {
    actions.add('previous');
  }

  @override
  Future<void> next() async {
    actions.add('next');
  }

  @override
  Future<void> stop() async {
    actions.add('stop');
  }
}

class _FakeHotkeyPlatform implements HotkeyPlatform {
  final List<GlobalHotkeyDefinition> registered = [];
  final Map<GlobalHotkeyAction, VoidCallback> handlers = {};
  int unregisterAllCalls = 0;
  final Set<GlobalHotkeyAction> failActions = {};

  @override
  Future<void> register(
    GlobalHotkeyDefinition definition,
    VoidCallback onPressed,
  ) async {
    if (failActions.contains(definition.action)) {
      throw PlatformException(code: 'reserved');
    }
    registered.add(definition);
    handlers[definition.action] = onPressed;
  }

  @override
  Future<void> unregisterAll() async {
    unregisterAllCalls++;
    registered.clear();
    handlers.clear();
  }
}

Future<PlayerController> _controller([
  Map<String, Object> prefs = const {},
]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  return PlayerController(sp, bindAudio: false)..playlist.clear();
}

void main() {
  group('tray snapshot', () {
    test('shows transport disabled for an empty playlist', () async {
      final c = await _controller();
      final snap = buildTraySnapshot(c, windowVisible: true);
      expect(snap.tooltip, 'amplayer');
      TrayMenuItemModel item(TrayAction a) =>
          snap.items.firstWhere((i) => i.action == a);
      expect(item(TrayAction.toggleWindow).label, 'Hide Window');
      expect(item(TrayAction.toggleWindow).enabled, isTrue);
      expect(item(TrayAction.playPause).label, 'Play');
      expect(item(TrayAction.playPause).enabled, isFalse);
      expect(item(TrayAction.previous).enabled, isFalse);
      expect(item(TrayAction.next).enabled, isFalse);
      expect(item(TrayAction.stop).enabled, isFalse);
      expect(item(TrayAction.quit).label, 'Quit amplayer');
      expect(snap.items.where((i) => i.isSeparator).length, 2);
    });

    test('reflects track title, playback state and hidden window', () async {
      final c = await _controller();
      c.playlist.add(Track.demo());
      c.playing = true;
      final snap = buildTraySnapshot(c, windowVisible: false);
      expect(snap.tooltip, contains(Track.demo().displayTitle));
      TrayMenuItemModel item(TrayAction a) =>
          snap.items.firstWhere((i) => i.action == a);
      expect(item(TrayAction.toggleWindow).label, 'Show Window');
      expect(item(TrayAction.playPause).label, 'Pause');
      expect(item(TrayAction.playPause).enabled, isTrue);
      expect(item(TrayAction.previous).enabled, isTrue);
      expect(item(TrayAction.next).enabled, isTrue);
      expect(item(TrayAction.stop).enabled, isTrue);
    });
  });

  group('TrayController', () {
    test('initializes tray and syncs tooltip and menu', () async {
      final c = await _controller();
      final platform = _FakeTrayPlatform();
      final window = _FakeWindow();
      final tray = TrayController(
        c,
        platform: platform,
        window: window,
        onQuit: () async {},
      );
      await tray.start();
      expect(
        platform.calls.first,
        'initialize:assets/tray_icon.png|assets/tray_icon.ico',
      );
      expect(platform.tooltips.last, 'amplayer');
      expect(platform.menus.length, 1);
      expect(platform.menus.last.first.label, 'Hide Window');
      await tray.dispose();
      expect(platform.destroyed, isTrue);
    });

    test('updates menu and tooltip when player state changes', () async {
      final c = await _controller();
      final platform = _FakeTrayPlatform();
      final tray = TrayController(
        c,
        platform: platform,
        window: _FakeWindow(),
        onQuit: () async {},
      );
      await tray.start();
      final initialMenus = platform.menus.length;
      c.playlist.add(Track.demo());
      c.playing = true;
      await tray.sync();
      expect(platform.menus.length, initialMenus + 1);
      expect(
        platform.menus.last
            .firstWhere((i) => i.action == TrayAction.playPause)
            .label,
        'Pause',
      );
      expect(platform.tooltips.last, contains(Track.demo().displayTitle));
      // Unrelated notifications that leave the snapshot unchanged do not
      // rebuild the native menu.
      final menuCount = platform.menus.length;
      c.setVolume(0.3);
      await tray.sync();
      expect(platform.menus.length, menuCount);
      await tray.dispose();
    });

    test('icon activation shows the window and toggles visibility', () async {
      final c = await _controller();
      final platform = _FakeTrayPlatform();
      final window = _FakeWindow()..visible = false;
      final tray = TrayController(
        c,
        platform: platform,
        window: window,
        onQuit: () async {},
      );
      await tray.start();
      expect(platform.menus.last.first.label, 'Show Window');
      platform.onActivate!();
      await pumpEventQueue();
      await tray.sync();
      expect(window.showCalls, 1);
      expect(platform.menus.last.first.label, 'Hide Window');

      platform.onAction!(TrayAction.toggleWindow);
      await pumpEventQueue();
      await tray.sync();
      expect(window.hideCalls, 1);
      expect(platform.menus.last.first.label, 'Show Window');

      platform.onAction!(TrayAction.toggleWindow);
      await pumpEventQueue();
      await tray.sync();
      expect(window.showCalls, 2);
      await tray.dispose();
    });

    test('dispatches transport actions to the player', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = _RecordingController(prefs);
      final platform = _FakeTrayPlatform();
      final tray = TrayController(
        c,
        platform: platform,
        window: _FakeWindow(),
        onQuit: () async {},
      );
      await tray.start();
      for (final action in [
        TrayAction.playPause,
        TrayAction.previous,
        TrayAction.next,
        TrayAction.stop,
      ]) {
        platform.onAction!(action);
      }
      await pumpEventQueue();
      expect(c.actions, ['togglePlay', 'previous', 'next', 'stop']);
      await tray.dispose();
    });

    test('quit destroys the tray before invoking onQuit', () async {
      final c = await _controller();
      final platform = _FakeTrayPlatform();
      var quit = false;
      final tray = TrayController(
        c,
        platform: platform,
        window: _FakeWindow(),
        onQuit: () async {
          expect(platform.destroyed, isTrue);
          quit = true;
        },
      );
      await tray.start();
      platform.onAction!(TrayAction.quit);
      await pumpEventQueue();
      expect(quit, isTrue);
      expect(platform.destroyed, isTrue);
    });

    test('tray failures are caught and do not crash', () async {
      final c = await _controller();
      final platform = _FakeTrayPlatform()..failSetMenu = true;
      final tray = TrayController(
        c,
        platform: platform,
        window: _FakeWindow(),
        onQuit: () async {},
      );
      await tray.start();
      c.playlist.add(Track.demo());
      await tray.sync();
      await tray.dispose();
      expect(platform.destroyed, isTrue);
    });
  });

  group('GlobalHotkeyController', () {
    test('default bindings cover transport and volume', () {
      final actions = defaultGlobalHotkeys.map((b) => b.action).toSet();
      expect(actions, {
        GlobalHotkeyAction.playPause,
        GlobalHotkeyAction.previous,
        GlobalHotkeyAction.next,
        GlobalHotkeyAction.volumeUp,
        GlobalHotkeyAction.volumeDown,
        GlobalHotkeyAction.stop,
      });
      for (final b in defaultGlobalHotkeys) {
        expect(b.modifiers, [
          GlobalHotkeyModifier.control,
          GlobalHotkeyModifier.alt,
        ]);
      }
    });

    test('registers bindings when enabled and dispatches actions', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = _RecordingController(prefs);
      final platform = _FakeHotkeyPlatform();
      final hotkeys = GlobalHotkeyController(c, platform);
      await hotkeys.start();
      expect(platform.registered.length, defaultGlobalHotkeys.length);
      expect(hotkeys.failedActions, isEmpty);

      platform.handlers[GlobalHotkeyAction.playPause]!();
      platform.handlers[GlobalHotkeyAction.previous]!();
      platform.handlers[GlobalHotkeyAction.next]!();
      platform.handlers[GlobalHotkeyAction.stop]!();
      await pumpEventQueue();
      expect(c.actions, ['togglePlay', 'previous', 'next', 'stop']);

      c.setVolume(0.5);
      platform.handlers[GlobalHotkeyAction.volumeUp]!();
      expect(c.volume, closeTo(0.55, 1e-9));
      platform.handlers[GlobalHotkeyAction.volumeDown]!();
      expect(c.volume, closeTo(0.5, 1e-9));

      await hotkeys.dispose();
      expect(platform.unregisterAllCalls, 1);
    });

    test('disabling unregisters and re-enabling registers again', () async {
      final c = await _controller();
      final platform = _FakeHotkeyPlatform();
      final hotkeys = GlobalHotkeyController(c, platform);
      await hotkeys.start();
      expect(platform.registered, isNotEmpty);

      c.toggleGlobalHotkeys();
      await hotkeys.sync();
      expect(c.globalHotkeysEnabled, isFalse);
      expect(platform.unregisterAllCalls, 1);
      expect(platform.registered, isEmpty);

      // Disabled hotkeys never fire even if a stale handler is invoked.
      final stale = platform.handlers[GlobalHotkeyAction.stop];
      expect(stale, isNull);

      c.toggleGlobalHotkeys();
      await hotkeys.sync();
      expect(c.globalHotkeysEnabled, isTrue);
      expect(platform.registered.length, defaultGlobalHotkeys.length);
      await hotkeys.dispose();
    });

    test(
      'registration failures are recorded without stopping others',
      () async {
        final c = await _controller();
        final platform = _FakeHotkeyPlatform()
          ..failActions.add(GlobalHotkeyAction.volumeUp);
        final hotkeys = GlobalHotkeyController(c, platform);
        await hotkeys.start();
        expect(hotkeys.failedActions, {GlobalHotkeyAction.volumeUp});
        expect(platform.registered.length, defaultGlobalHotkeys.length - 1);
        expect(
          platform.registered.map((b) => b.action),
          isNot(contains(GlobalHotkeyAction.volumeUp)),
        );
        await hotkeys.dispose();
      },
    );

    test('globalHotkeysEnabled preference persists', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      expect(c.globalHotkeysEnabled, isTrue);
      c.setGlobalHotkeysEnabled(false);
      final reopened = PlayerController(prefs, bindAudio: false);
      expect(reopened.globalHotkeysEnabled, isFalse);

      SharedPreferences.setMockInitialValues({'globalHotkeysEnabled': false});
      final prefs2 = await SharedPreferences.getInstance();
      final c2 = PlayerController(prefs2, bindAudio: false);
      expect(c2.globalHotkeysEnabled, isFalse);
      c2.toggleGlobalHotkeys();
      expect(c2.globalHotkeysEnabled, isTrue);
    });
  });
}

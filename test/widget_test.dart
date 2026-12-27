import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/models/track.dart';
import 'package:amplayer/services/window_title.dart';
import 'package:amplayer/skin.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/state/spectrum_data.dart';
import 'package:amplayer/utils/format.dart';
import 'package:amplayer/utils/metadata.dart';
import 'package:amplayer/utils/playlist_io.dart';
import 'package:amplayer/widgets/digital_display.dart';
import 'package:amplayer/widgets/main_window.dart';
import 'package:amplayer/widgets/playlist_window.dart';
import 'package:amplayer/widgets/skin_widgets.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

void main() {
  test('Track.fromPath parses artist and title from file name', () {
    final t = Track.fromPath('/music/05. Lady Gaga - Judas.mp3');
    expect(t.artist, 'Lady Gaga');
    expect(t.title, 'Judas');
    expect(t.displayTitle, 'Lady Gaga - Judas');
    expect(t.isAsset, isFalse);
  });

  test('Track.fromPath falls back to file name as title', () {
    final t = Track.fromPath('/music/untitled_track.wav');
    expect(t.artist, 'Unknown Artist');
    expect(t.title, 'untitled track');
    expect(t.displayTitle, 'untitled track');
  });

  test('Only formats SoLoud cannot decode need platform conversion', () {
    expect(PlayerController.needsPlatformDecode('/music/song.mp3'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.WAV'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.flac'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.ogg'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.opus'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.aif'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.aiff'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.aifc'), isFalse);
    expect(PlayerController.needsPlatformDecode('/music/song.m4a'), isTrue);
    expect(PlayerController.needsPlatformDecode('/music/song.m4b'), isTrue);
    expect(PlayerController.needsPlatformDecode('/music/song.AAC'), isTrue);
    expect(PlayerController.needsPlatformDecode('/music/song.alac'), isTrue);
    expect(PlayerController.needsPlatformDecode('/music/song.wma'), isTrue);
    expect(PlayerController.needsPlatformDecode('/music/song.mp1'), isTrue);
    expect(PlayerController.needsPlatformDecode('/music/song.MP2'), isTrue);
    expect(PlayerController.isAiff('/music/song.aif'), isTrue);
    expect(PlayerController.isAiff('/music/song.AIFF'), isTrue);
    expect(PlayerController.isAiff('/music/song.aifc'), isTrue);
    expect(PlayerController.isAiff('/music/song.mp2'), isFalse);
    expect(PlayerController.needsPredecode('/music/song.aif'), isTrue);
    expect(PlayerController.needsPredecode('/music/song.aiff'), isTrue);
    expect(PlayerController.needsPredecode('/music/song.aifc'), isTrue);
    expect(PlayerController.needsPredecode('/music/song.mp1'), isTrue);
    expect(PlayerController.needsPredecode('/music/song.mp2'), isTrue);
    expect(PlayerController.needsPredecode('/music/song.m4b'), isTrue);
    expect(PlayerController.needsPredecode('/music/song.mp3'), isFalse);
    expect(PlayerController.decoderFormatHint('/music/book.m4b'), 'm4a');
    expect(PlayerController.decoderFormatHint('/music/book.M4B'), 'm4a');
    expect(PlayerController.decoderFormatHint('/music/song.m4a'), 'm4a');
    expect(PlayerController.decoderFormatHint('/music/song.aifc'), 'aiff');
    expect(PlayerController.decoderFormatHint('/music/song.mp3'), 'mp3');
  });

  test('Track JSON round-trips', () {
    final t = Track.demo();
    final copy = Track.fromJson(t.toJson());
    expect(copy.title, t.title);
    expect(copy.artist, t.artist);
    expect(copy.isAsset, isTrue);
    expect(copy.duration, t.duration);
    expect(copy.album, t.album);
    expect(copy.bitrate, t.bitrate);
    expect(copy.sampleRate, t.sampleRate);
    expect(copy.channels, t.channels);
  });

  test('Track.applyMetadata overrides fallback fields', () {
    final t = Track.fromPath('/music/unknown_file.mp3');
    t.applyMetadata(
      const TrackMetadata(
        title: 'Real Title',
        artist: 'Real Artist',
        album: 'Album',
        genre: 'Rock',
        year: 1999,
        bitrate: 320,
        sampleRate: 48000,
        channels: 2,
        duration: Duration(minutes: 3),
      ),
    );
    expect(t.title, 'Real Title');
    expect(t.artist, 'Real Artist');
    expect(t.displayTitle, 'Real Artist - Real Title');
    expect(t.album, 'Album');
    expect(t.genre, 'Rock');
    expect(t.year, 1999);
    expect(t.bitrate, 320);
    expect(t.sampleRate, 48000);
    expect(t.channels, 2);
    expect(t.duration, const Duration(minutes: 3));
  });

  test('fmtDuration formats durations', () {
    expect(fmtDuration(null), '--:--');
    expect(fmtDuration(const Duration(seconds: 0)), '0:00');
    expect(fmtDuration(const Duration(minutes: 2, seconds: 11)), '2:11');
    expect(fmtDuration(const Duration(minutes: 7, seconds: 5)), '7:05');
  });

  test('formatWindowTitle formats Winamp-style titles', () {
    expect(
      formatWindowTitle(trackTitle: null, status: PlaybackStatus.stopped),
      'amplayer',
    );
    expect(
      formatWindowTitle(trackTitle: '', status: PlaybackStatus.playing),
      'amplayer',
    );
    expect(
      formatWindowTitle(
        trackTitle: 'Artist - Title',
        status: PlaybackStatus.playing,
      ),
      'Artist - Title - amplayer',
    );
    expect(
      formatWindowTitle(
        trackTitle: 'Artist - Title',
        status: PlaybackStatus.paused,
      ),
      'Artist - Title [Paused] - amplayer',
    );
    expect(
      formatWindowTitle(
        trackTitle: 'Artist - Title',
        status: PlaybackStatus.stopped,
      ),
      'Artist - Title [Stopped] - amplayer',
    );
    expect(
      formatWindowTitle(
        trackTitle: 'untitled track',
        status: PlaybackStatus.playing,
      ),
      'untitled track - amplayer',
    );
  });

  test('playbackStatus tracks playing, paused and stopped', () async {
    final c = await _testController();
    expect(c.playbackStatus, PlaybackStatus.stopped);
    await c.playIndex(0);
    expect(c.playbackStatus, PlaybackStatus.playing);
    await c.pause();
    expect(c.playbackStatus, PlaybackStatus.paused);
    await c.stop();
    expect(c.playbackStatus, PlaybackStatus.stopped);
  });

  test('WindowTitleSync updates the title only when it changes', () async {
    final c = await _testController();
    final titles = <String>[];
    final sync = WindowTitleSync(
      c,
      setTitle: (title) async => titles.add(title),
    );
    addTearDown(sync.dispose);

    await sync.applyCurrent();
    expect(titles, ['amplayer - Retro Synth Demo [Stopped] - amplayer']);

    // Unrelated controller notifications (position, volume, filters) must not
    // reach the native window manager.
    c.setVolume(0.5);
    c.setFilter('retro');
    await Future<void>.delayed(Duration.zero);
    expect(titles.length, 1);

    await c.playIndex(0);
    await Future<void>.delayed(Duration.zero);
    expect(titles.last, 'amplayer - Retro Synth Demo - amplayer');

    // Pausing twice is a single title change.
    await c.pause();
    await c.pause();
    await Future<void>.delayed(Duration.zero);
    expect(titles.last, 'amplayer - Retro Synth Demo [Paused] - amplayer');

    await c.stop();
    await Future<void>.delayed(Duration.zero);
    expect(titles.last, 'amplayer - Retro Synth Demo [Stopped] - amplayer');
    expect(titles.length, 4);

    // No current track falls back to the plain app name.
    c.clearPlaylist();
    await Future<void>.delayed(Duration.zero);
    expect(titles.last, 'amplayer');
  });

  test('WindowTitleSync swallows platform channel errors', () async {
    final c = await _testController();
    final sync = WindowTitleSync(
      c,
      setTitle: (_) async => throw MissingPluginException('no window manager'),
    );
    addTearDown(sync.dispose);
    await sync.applyCurrent();
    await c.playIndex(0);
    await Future<void>.delayed(Duration.zero);
    await c.stop();
    await Future<void>.delayed(Duration.zero);
  });

  test('Equalizer presets update bands and auto preamp', () async {
    final c = await _testController();
    c.applyPreset('Rock');
    expect(c.eqPresetName, 'Rock');
    expect(c.eqBands.first, 5.0);
    c.toggleEqAuto();
    expect(c.eqAuto, isTrue);
    expect(c.preamp, -5.0);
    c.setBand(0, 10.0);
    expect(c.eqPresetName, 'Custom');
    expect(c.preamp, -10.0);
  });

  testWidgets('SevenSegmentDisplay renders', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: SevenSegmentDisplay(text: '2:11')),
        ),
      ),
    );
    expect(find.byType(SevenSegmentDisplay), findsOneWidget);
  });

  testWidgets('SkinButton fires onTap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SkinButton(
              width: 46,
              height: 44,
              onTap: () => taps++,
              child: const Icon(Icons.play_arrow),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(SkinButton));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('Main menu popup opens from the W button', (tester) async {
    final c = await _testController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: MainWindow(c: c)),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Main menu').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('About amplayer'), findsOneWidget);
    expect(find.text('Media Library'), findsOneWidget);
    expect(find.text('Add dir...'), findsOneWidget);
  });

  testWidgets('Main menu switches between Original, Bento and Modern themes', (
    tester,
  ) async {
    final c = await _testController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: MainWindow(c: c)),
        ),
      ),
    );
    Future<void> choose(String label) async {
      await tester.tap(find.byTooltip('Main menu').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text(label));
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await choose('Theme: Bento');
    expect(c.theme, AppTheme.bento);
    expect(Skin.palette, SkinPalette.bento);
    expect(Skin.style, SkinStyle.glossy);

    await choose('Theme: Modern');
    expect(c.theme, AppTheme.modern);
    expect(Skin.palette, SkinPalette.modern);
    expect(Skin.style, SkinStyle.modern);

    await choose('Theme: Original');
    expect(c.theme, AppTheme.original);
    expect(Skin.palette, SkinPalette.original);
    expect(Skin.style, SkinStyle.classic);
  });

  test('Themes combine palettes with their surface styles', () {
    addTearDown(() => Skin.applyTheme(AppTheme.original));
    Skin.applyTheme(AppTheme.original);
    expect(Skin.style, SkinStyle.classic);
    expect(raisedDecoration(), isA<BevelDecoration>());
    expect(Skin.windowDecoration, isA<BevelDecoration>());
    expect(insetDecoration(), isA<BevelDecoration>());

    Skin.applyTheme(AppTheme.bento);
    expect(Skin.style, SkinStyle.glossy);
    expect(raisedDecoration(), isA<BoxDecoration>());
    expect(raisedDecoration(pressed: true), isA<BoxDecoration>());

    Skin.applyTheme(AppTheme.modern);
    expect(Skin.palette, SkinPalette.modern);
    expect(Skin.style, SkinStyle.modern);
    expect(raisedDecoration(), isA<BoxDecoration>());
    expect(Skin.screenRadius, 12);
  });

  test('Classic theme embosses button text and symbols', () {
    addTearDown(() => Skin.applyTheme(AppTheme.original));
    Skin.applyTheme(AppTheme.original);
    expect(Skin.onButton.computeLuminance(), lessThan(0.2));
    expect(SkinText.button().shadows, isNotNull);
    expect(SkinText.button().shadows!.single.offset, const Offset(0.8, 0.8));

    Skin.applyTheme(AppTheme.bento);
    expect(SkinText.button().shadows, isNull);

    Skin.applyTheme(AppTheme.modern);
    expect(SkinText.button().shadows, isNull);
  });

  testWidgets('Right-click in the main window opens the main menu', (
    tester,
  ) async {
    final c = await _testController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => MainWindow(c: c),
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(MainWindow)),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('About amplayer'), findsOneWidget);
    expect(find.text('Media Library'), findsOneWidget);
    expect(find.text('Add dir...'), findsOneWidget);
    expect(find.text('File info...'), findsOneWidget);
    expect(find.text('Time remaining'), findsOneWidget);
    expect(find.text('Stop after current'), findsOneWidget);
    expect(find.text('Stop with fadeout'), findsOneWidget);
    expect(find.text('Jump to time...'), findsOneWidget);
    expect(find.text('History...'), findsOneWidget);
    expect(find.text('Bookmarks...'), findsOneWidget);
    expect(find.text('Bookmark current track'), findsOneWidget);

    expect(c.showEq, isTrue);
    await tester.tap(find.text('Equalizer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.showEq, isFalse);
  });

  testWidgets('Mouse wheel adjusts volume, balance and seeks', (tester) async {
    final c = await _testController();
    c.playlist.clear();
    c.playlist.add(
      Track(
        id: 'long',
        title: 'Long',
        artist: 'Artist',
        path: '/music/long.mp3',
        duration: const Duration(minutes: 4),
      ),
    );
    await c.playIndex(0);
    c.setVolume(0.5);
    c.setBalance(0.0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => MainWindow(c: c),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    Future<void> scrollAt(Finder finder, double dy) async {
      pointer.hover(tester.getCenter(finder));
      await tester.sendEventToBinding(pointer.scroll(Offset(0, dy)));
      await tester.pump();
    }

    await scrollAt(find.byType(VolumeSlider), -120);
    expect(c.volume, closeTo(0.55, 1e-9));
    await scrollAt(find.byType(VolumeSlider), 120);
    expect(c.volume, closeTo(0.5, 1e-9));
    c.setVolume(0.98);
    await tester.pump();
    await scrollAt(find.byType(VolumeSlider), -120);
    expect(c.volume, 1.0);

    await scrollAt(find.byType(BalanceSlider), -120);
    expect(c.balance, closeTo(0.05, 1e-9));
    await scrollAt(find.byType(BalanceSlider), 120);
    await scrollAt(find.byType(BalanceSlider), 120);
    expect(c.balance, closeTo(-0.05, 1e-9));

    // Seek ±5 s, clamped to the track bounds.
    await scrollAt(find.byType(SeekBar), -120);
    expect(c.position, const Duration(seconds: 5));
    await scrollAt(find.byType(SeekBar), 120);
    expect(c.position, Duration.zero);
    await scrollAt(find.byType(SeekBar), 120);
    expect(c.position, Duration.zero);
    await c.seek(const Duration(minutes: 4) - const Duration(seconds: 2));
    await tester.pump();
    await scrollAt(find.byType(SeekBar), -120);
    expect(c.position, const Duration(minutes: 4));

    // Let the balance slider's double-tap recognizer time out.
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('Alt+E / Alt+G / Alt+L toggle panels', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(c.showEq, isTrue);
    expect(c.showPlaylist, isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(c.showEq, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(c.showEq, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pump();
    expect(c.showPlaylist, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(c.showEq, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(c.showEq, isTrue);
    expect(c.showPlaylist, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  });

  testWidgets('Playlist filter narrows the visible tracks', (tester) async {
    final c = await _testController();
    c.addFiles([
      '/music/Artist One - Alpha.mp3',
      '/music/Artist Two - Beta.mp3',
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => PlaylistWindow(c: c),
            ),
          ),
        ),
      ),
    );
    expect(find.text('1. amplayer - Retro Synth Demo'), findsOneWidget);
    expect(find.text('2. Artist One - Alpha'), findsOneWidget);
    expect(find.text('3. Artist Two - Beta'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'beta');
    await tester.pump();
    expect(find.textContaining('Beta'), findsOneWidget);
    expect(find.textContaining('Alpha'), findsNothing);
  });

  testWidgets('Stage adapts to portrait and landscape screens', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // Phone portrait
    tester.view.devicePixelRatio = 3.0;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.byType(MainWindow), findsOneWidget);
    // Tall portrait screens stretch the playlist editor to fill the stage.
    expect(
      tester.widget<PlaylistWindow>(find.byType(PlaylistWindow)).expand,
      isTrue,
    );

    // Phone landscape (Android uses a two-column stage)
    tester.view.physicalSize = const Size(844 * 3, 390 * 3);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.byType(MainWindow), findsOneWidget);
    expect(
      tester.widget<PlaylistWindow>(find.byType(PlaylistWindow)).expand,
      isFalse,
    );
  });

  test('infoLine reflects probed stream metadata', () async {
    final c = await _testController();
    expect(c.infoLine, '352KBPS  MONO  22.0KHZ');
    c.playlist.add(
      Track(
        id: 't2',
        title: 'Song',
        artist: 'Artist',
        path: '/music/song.flac',
        bitrate: 900,
        sampleRate: 48000,
        channels: 2,
      ),
    );
    c.playlist.removeAt(0);
    c.currentIndex = 0;
    expect(c.infoLine, '900KBPS  STEREO  48.0KHZ');
  });

  test('Volume, mute and persistence', () async {
    final c = await _testController();
    c.setVolume(0.35);
    expect(c.volume, closeTo(0.35, 1e-9));
    c.toggleMute();
    expect(c.muted, isTrue);
    // Raising the volume unmutes.
    c.setVolume(0.6);
    expect(c.muted, isFalse);
    expect(c.volume, closeTo(0.6, 1e-9));
  });

  test('Balance clamps to [-1, 1] and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = PlayerController(prefs, bindAudio: false);
    expect(c.balance, 0.0);
    c.setBalance(-0.4);
    expect(c.balance, closeTo(-0.4, 1e-9));
    c.setBalance(2.0);
    expect(c.balance, 1.0);
    final c2 = PlayerController(prefs, bindAudio: false);
    expect(c2.balance, 1.0);
    c2.setBalance(-2.0);
    expect(c2.balance, -1.0);
  });

  test('addFiles skips duplicate paths', () async {
    final c = await _testController();
    final before = c.playlist.length;
    c.addFiles([
      '/music/A.mp3',
      '/music/A.mp3',
      '/music\\A.mp3',
      '/music/B.mp3',
    ]);
    expect(c.playlist.length, before + 2);
    c.addFiles(['/music/B.mp3']);
    expect(c.playlist.length, before + 2);
  });

  test('Multi-select and reorder keep the current track', () async {
    final c = await _testController();
    c.addFiles([
      '/music/A - One.mp3',
      '/music/B - Two.mp3',
      '/music/C - Three.mp3',
    ]);
    expect(c.playlist.length, 4);
    final current = c.playlist[c.currentIndex];
    c.toggleSelect(0); // deselect the current track (demo)
    c.toggleSelect(2);
    c.toggleSelect(3);
    expect(c.selected, containsAll([2, 3]));
    c.reorder(3, 0);
    expect(c.playlist.first.displayTitle, 'C - Three');
    expect(c.currentTrack, same(current));
    expect(c.playlist[c.currentIndex], same(current));
    // Selection follows the moved tracks: Three -> 0, Two -> 3.
    expect(c.selected, containsAll([0, 3]));
    expect(c.currentIndex, 1);
    c.removeSelected();
    expect(c.playlist.any((t) => t.title == 'C - Three'), isFalse);
    expect(c.playlist.any((t) => t.title == 'B - Two'), isFalse);
    expect(c.playlist.map((t) => t.title), ['Retro Synth Demo', 'One']);
    expect(c.currentTrack, same(current));
  });

  test('M3U and PLS playlists parse and build', () {
    final m3u =
        '#EXTM3U\n#EXTINF:10,Artist - Song\n/music/song.mp3\n'
        'relative/track.flac\n\n';
    final parsed = parsePlaylistContent(
      m3u,
      baseDir: '/playlists',
      fileName: 'a.m3u',
    );
    expect(parsed, [
      p.normalize('/music/song.mp3'),
      p.normalize(p.join('/playlists', 'relative/track.flac')),
    ]);

    final pls =
        '[playlist]\nFile2=/music/b.mp3\nFile1=/music/a.mp3\n'
        'Title1=A\nLength1=12\nNumberOfEntries=2\nVersion=2\n';
    expect(parsePlaylistContent(pls, fileName: 'x.pls'), [
      p.normalize('/music/a.mp3'),
      p.normalize('/music/b.mp3'),
    ]);

    final tracks = [
      Track(
        id: '1',
        title: 'Song',
        artist: 'Artist',
        path: '/music/song.mp3',
        duration: const Duration(seconds: 65),
      ),
    ];
    final built = buildM3u(tracks);
    expect(built, contains('#EXTM3U'));
    expect(built, contains('#EXTINF:65,Artist - Song'));
    expect(built, contains('/music/song.mp3'));
    final plsBuilt = buildPls(tracks);
    expect(plsBuilt, contains('File1=/music/song.mp3'));
    expect(plsBuilt, contains('NumberOfEntries=1'));
    expect(parsePlaylistContent(plsBuilt, fileName: 'e.pls'), [
      p.normalize('/music/song.mp3'),
    ]);
  });

  test('probeTrackMetadata reads WAV duration, bitrate and channels', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_meta_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/Artist - Tone.wav');
    const sampleRate = 44100;
    const channels = 2;
    const bits = 16;
    const frames = sampleRate ~/ 4; // 0.25 s
    final dataSize = frames * channels * (bits ~/ 8);
    final bytes = BytesBuilder();
    final header = ByteData(44)
      ..setUint32(0, 0x46464952, Endian.little) // RIFF
      ..setUint32(4, 36 + dataSize, Endian.little)
      ..setUint32(8, 0x45564157, Endian.little) // WAVE
      ..setUint32(12, 0x20746D66, Endian.little) // 'fmt '
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little) // PCM
      ..setUint16(22, channels, Endian.little)
      ..setUint32(24, sampleRate, Endian.little)
      ..setUint32(28, sampleRate * channels * (bits ~/ 8), Endian.little)
      ..setUint16(32, channels * (bits ~/ 8), Endian.little)
      ..setUint16(34, bits, Endian.little)
      ..setUint32(36, 0x61746164, Endian.little) // 'data'
      ..setUint32(40, dataSize, Endian.little);
    bytes.add(header.buffer.asUint8List());
    bytes.add(Uint8List(dataSize));
    await file.writeAsBytes(bytes.toBytes());

    final meta = await probeTrackMetadata(file.path);
    expect(meta, isNotNull);
    expect(meta!.sampleRate, sampleRate);
    expect(meta.channels, channels);
    expect(meta.bitrate, 1411);
    expect(meta.duration!.inMilliseconds, closeTo(250, 5));
  });

  test('SpectrumData maps FFT bins to log-spaced bars', () {
    final s = SpectrumData(barCount: 28);
    final fft = Float32List(256);
    fft[1] = 1.0; // ~86 Hz -> first bars
    fft[5] = 0.5; // ~430 Hz -> around bar 10
    fft[170] = 0.5; // ~14.6 kHz -> last bars
    s.updateFromFft(fft);
    expect(s.live, isTrue);
    expect(s.targets.first, greaterThan(0.3));
    expect(s.targets[10], greaterThan(0.05));
    expect(s.targets.last, greaterThan(0.05));
    expect(s.targets.every((v) => v >= 0.0 && v <= 1.0), isTrue);
    s.reset();
    expect(s.live, isFalse);
    expect(s.targets.every((v) => v == 0), isTrue);
  });

  testWidgets('Seek bar has a real width and seeks on tap', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    c.playlist.clear();
    c.playlist.add(
      Track(
        id: 'long',
        title: 'Long',
        artist: 'Artist',
        path: '/music/long.mp3',
        duration: const Duration(minutes: 4),
      ),
    );
    c.playIndex(0);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    final seekBar = find.byType(SeekBar);
    expect(seekBar, findsOneWidget);
    final size = tester.getSize(seekBar);
    expect(size.width, greaterThan(200));
    expect(size.height, greaterThan(10));

    // Tapping the middle of the bar seeks to roughly half the track.
    await tester.tapAt(tester.getCenter(seekBar));
    await tester.pump();
    expect(c.position.inSeconds, inInclusiveRange(110, 130));
  });

  testWidgets('Volume slider and mute button update the controller', (
    tester,
  ) async {
    final c = await _testController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => MainWindow(c: c),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(VolumeSlider), findsOneWidget);
    await tester.drag(find.byType(VolumeSlider), const Offset(-400, 0));
    await tester.pump();
    expect(c.volume, lessThan(0.1));
    expect(find.byType(BalanceSlider), findsOneWidget);
    await tester.drag(find.byType(BalanceSlider), const Offset(-400, 0));
    await tester.pump();
    expect(c.balance, lessThan(-0.9));
    await tester.drag(find.byType(BalanceSlider), const Offset(800, 0));
    await tester.pump();
    expect(c.balance, greaterThan(0.9));
    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    expect(c.muted, isTrue);
    expect(find.byTooltip('Unmute'), findsOneWidget);
    // Let the balance slider's double-tap recognizer time out.
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('Playlist long-press toggles multi-selection', (tester) async {
    final c = await _testController();
    c.addFiles([
      '/music/Artist One - Alpha.mp3',
      '/music/Artist Two - Beta.mp3',
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => PlaylistWindow(c: c),
            ),
          ),
        ),
      ),
    );
    await tester.longPress(find.text('2. Artist One - Alpha'));
    await tester.pump();
    expect(c.selected, contains(1));
    await tester.longPress(find.text('3. Artist Two - Beta'));
    await tester.pump();
    expect(c.selected, containsAll([1, 2]));
  });

  testWidgets('Keyboard shortcuts control playback, volume and panels', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    c.playlist.add(
      Track(
        id: 't2',
        title: 'Two',
        artist: 'Artist',
        path: '/music/two.mp3',
        duration: const Duration(seconds: 30),
      ),
    );
    c.playIndex(0);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    // Transport: Space, C, X, V, B, Z.
    expect(c.playing, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(c.playing, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(c.playing, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.pump();
    expect(c.playing, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await tester.pump();
    expect(c.playing, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pump();
    expect(c.currentIndex, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(c.currentIndex, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.pump();
    expect(c.playing, isFalse);
    expect(c.position, Duration.zero);

    // Toggles: S, R, M.
    expect(c.shuffle, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.shuffle, isTrue);
    final r0 = c.repeat;
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(c.repeat, isNot(r0));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(c.muted, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(c.muted, isFalse);

    // Volume arrows.
    final v0 = c.volume;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(c.volume, closeTo((v0 + 0.05).clamp(0.0, 1.0), 1e-9));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(c.volume, closeTo(v0, 1e-9));

    // Ctrl+Shift+3 / 1 sort by file path / title.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    expect(c.playlist.first.title, 'Two');
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(c.playlist.first.title, 'Retro Synth Demo');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    // Ctrl+A selects all, Ctrl+I inverts, Alt+Up moves, Delete removes.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.selected.containsAll([0, 1]), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(c.selected, isEmpty);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    c.toggleSelect(1);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(c.playlist.first.title, 'Two');
    expect(c.selected, contains(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump();
    expect(c.playlist.length, 1);
    expect(c.playlist.first.title, 'Retro Synth Demo');
  });

  testWidgets('Shortcuts are suspended while typing in a text field', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    final shuffleBefore = c.shuffle;
    final volumeBefore = c.volume;
    final themeBefore = c.theme;
    final indexBefore = c.currentIndex;
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.shuffle, shuffleBefore);

    // Numpad, Alt+S and main-row EQ keys are suspended while typing too.
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad8);
    await tester.pump();
    expect(c.volume, volumeBefore);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad3);
    await tester.pump();
    expect(c.currentIndex, indexBefore);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(c.theme, themeBefore);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(c.eqBands.first, 0.0);

    // Unfocusing restores the shortcuts.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.shuffle, !shuffleBefore);
  });

  testWidgets('Numpad shortcuts control transport, seek and volume', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    c.playlist.clear();
    for (var i = 0; i < 12; i++) {
      c.playlist.add(
        Track(
          id: 'n$i',
          title: 'Track $i',
          artist: 'Artist',
          path: '/music/$i.mp3',
          duration: const Duration(seconds: 60),
        ),
      );
    }
    await c.playIndex(0);
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    // Numpad 6 / 4: next / previous track.
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad6);
    await tester.pump();
    expect(c.currentIndex, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad4);
    await tester.pump();
    expect(c.currentIndex, 0);

    // Numpad 3 / 1: jump 10 tracks forward / back (wrapping).
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad3);
    await tester.pump();
    expect(c.currentIndex, 10);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad1);
    await tester.pump();
    expect(c.currentIndex, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad1);
    await tester.pump();
    expect(c.currentIndex, 2);

    // Numpad 5: play / resume.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(c.playing, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad5);
    await tester.pump();
    expect(c.playing, isTrue);

    // Numpad 9 / 7: fast-forward / rewind 5 seconds.
    await c.seek(const Duration(seconds: 20));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad9);
    await tester.pump();
    expect(c.position, const Duration(seconds: 25));
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad7);
    await tester.pump();
    expect(c.position, const Duration(seconds: 20));

    // Numpad 8 / 2: volume up / down 5%.
    final v0 = c.volume;
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad8);
    await tester.pump();
    expect(c.volume, closeTo((v0 + 0.05).clamp(0.0, 1.0), 1e-9));
    await tester.sendKeyEvent(LogicalKeyboardKey.numpad2);
    await tester.pump();
    expect(c.volume, closeTo(v0, 1e-9));

    // Numpad . opens the jump-to-track dialog.
    await tester.sendKeyEvent(LogicalKeyboardKey.numpadDecimal);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('JUMP TO TRACK'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('JUMP TO TRACK'), findsNothing);
  });

  testWidgets('Equalizer focused keys adjust bands, preamp and toggles', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Skin.applyTheme(AppTheme.original);
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    // Without equalizer focus the global R / S shortcuts still work, and the
    // main-row number keys do not change EQ bands.
    expect(c.shuffle, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.shuffle, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.shuffle, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(c.eqBands[0], 0.0);

    // Clicking the Equalizer panel focuses it for the EQ keys.
    await tester.tap(find.text('EQUALIZER'));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'equalizer');

    // 1-0 raise bands 1-10, Q-P lower them.
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(c.eqBands[0], 1.0);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
    await tester.pump();
    expect(c.eqBands[9], 1.0);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pump();
    expect(c.eqBands[0], 0.0);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.pump();
    expect(c.eqBands[9], 0.0);

    // R lowers band 4 instead of cycling repeat while EQ is focused.
    final repeat0 = c.repeat;
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(c.eqBands[3], -1.0);
    expect(c.repeat, repeat0);

    // S opens the preset dialog instead of toggling shuffle.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('EQ PRESETS'), findsOneWidget);
    expect(c.shuffle, isFalse);
    await tester.tap(find.text('Rock'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.eqPresetName, 'Rock');
    expect(c.eqBands[0], 5.0);
    expect(find.text('EQ PRESETS'), findsNothing);

    // Refocus after the dialog, then preamp with ` / Tab.
    await tester.tap(find.text('EQUALIZER'));
    await tester.pump();
    final p0 = c.preamp;
    await tester.sendKeyEvent(LogicalKeyboardKey.backquote);
    await tester.pump();
    expect(c.preamp, closeTo((p0 + 1).clamp(-20.0, 20.0), 1e-9));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(c.preamp, closeTo(p0, 1e-9));
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'equalizer');

    // N toggles EQ on/off, A toggles auto preamp.
    expect(c.eqEnabled, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pump();
    expect(c.eqEnabled, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pump();
    expect(c.eqEnabled, isTrue);
    expect(c.eqAuto, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.eqAuto, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.eqAuto, isFalse);

    // Clicking outside the equalizer returns to the global shortcuts.
    final band3 = c.eqBands[3];
    await tester.tapAt(
      tester.getTopLeft(find.byType(MainWindow)) + const Offset(300, 12),
    );
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'amplayer-stage');
    final repeatBefore = c.repeat;
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(c.repeat, isNot(repeatBefore));
    expect(c.eqBands[3], band3);
    expect(c.shuffle, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.shuffle, isTrue);
  });

  testWidgets('Alt+S cycles Original, Bento and Modern themes', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      Skin.applyTheme(AppTheme.original);
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(c.theme, AppTheme.original);
    expect(Skin.palette, SkinPalette.original);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.theme, AppTheme.bento);
    expect(Skin.palette, SkinPalette.bento);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.theme, AppTheme.modern);
    expect(Skin.palette, SkinPalette.modern);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(c.theme, AppTheme.original);
    expect(Skin.palette, SkinPalette.original);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(c.theme, AppTheme.bento);

    // The chosen theme is persisted through setTheme.
    expect((await SharedPreferences.getInstance()).getString('theme'), 'bento');
  });

  testWidgets('J opens jump dialog and F1 opens shortcuts help', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('JUMP TO TRACK'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('JUMP TO TRACK'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('KEYBOARD SHORTCUTS'), findsOneWidget);
    expect(find.text('Alt+E'), findsOneWidget);
    expect(find.text('Alt+G'), findsOneWidget);
    expect(find.text('Alt+L'), findsOneWidget);
    expect(find.text('Alt+S'), findsOneWidget);
    expect(find.text('Numpad 5'), findsOneWidget);
    expect(find.text('Numpad 0'), findsOneWidget);
    expect(find.text('EQ focused: 1–0'), findsOneWidget);
    expect(find.text('EQ focused: S'), findsOneWidget);
  });

  testWidgets('Playlist keyboard navigation selects and Enter plays', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    for (var i = 1; i <= 19; i++) {
      c.playlist.add(
        Track(
          id: 't$i',
          title: 'Track $i',
          artist: 'Artist',
          path: '/music/$i.mp3',
          duration: const Duration(seconds: 30),
        ),
      );
    }
    c.playIndex(0);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    // Clicking a row focuses the playlist and plays it.
    await tester.tap(find.byKey(const ValueKey('track_t1')));
    await tester.pump();
    expect(c.currentIndex, 1);
    expect(c.selected, {1});

    // Arrow keys move the selection without changing the volume.
    final volumeBefore = c.volume;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(c.selected, {2});
    expect(c.currentIndex, 1);
    expect(c.volume, volumeBefore);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(c.selected, {1});
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(c.selected, {0});

    // PageDown/PageUp jump a viewport page of full rows.
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(c.selected, {5});
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pump();
    expect(c.selected, {0});

    // End/Home jump to the last/first visible track.
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(c.selected, {19});
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(c.selected, {0});

    // Enter plays the selected track.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(c.selected, {1});
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(c.currentIndex, 1);
    expect(c.playing, isTrue);

    // Keys still bubble to global shortcuts while the playlist is focused.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(c.playing, isFalse);
  });

  test('Theme defaults to Original and persists theme choices', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = PlayerController(prefs, bindAudio: false);
    expect(c.theme, AppTheme.original);
    expect(Skin.palette, SkinPalette.original);
    expect(Skin.green, SkinPalette.original.green);

    c.setTheme(AppTheme.bento);
    expect(Skin.palette, SkinPalette.bento);
    expect(Skin.green, SkinPalette.bento.green);
    expect(prefs.getString('theme'), 'bento');

    final c2 = PlayerController(prefs, bindAudio: false);
    expect(c2.theme, AppTheme.bento);
    expect(Skin.palette, SkinPalette.bento);

    c2.setTheme(AppTheme.modern);
    expect(Skin.palette, SkinPalette.modern);
    expect(Skin.style, SkinStyle.modern);
    expect(prefs.getString('theme'), 'modern');

    final c3 = PlayerController(prefs, bindAudio: false);
    expect(c3.theme, AppTheme.modern);
    expect(Skin.palette, SkinPalette.modern);

    c3.setTheme(AppTheme.original);
    expect(Skin.palette, SkinPalette.original);
    expect(Skin.style, SkinStyle.classic);
  });

  testWidgets('Cmd/meta shortcut aliases work on macOS', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    expect(c.showEq, isTrue);
    c.addFiles(['/music/zzz.mp3']);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    expect(c.playlist.first.path, '/music/zzz.mp3');
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(c.playlist.first.title, 'Retro Synth Demo');
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    expect(c.playlist.first.title, 'Retro Synth Demo');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);

    c.toggleSelect(0);
    expect(c.selected, isEmpty);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.selected, contains(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(c.selected, isEmpty);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  });

  testWidgets('Playlist scroll offset survives focus changes', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = PlayerController(prefs, bindAudio: false);
    for (var i = 0; i < 100; i++) {
      c.playlist.add(
        Track(
          id: 't$i',
          title: 'Track $i',
          artist: 'Artist',
          path: '/music/track$i.mp3',
          duration: const Duration(seconds: 30),
        ),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 400,
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => PlaylistWindow(c: c),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1. amplayer - Retro Synth Demo'), findsOneWidget);

    ScrollableState scrollable() => tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ReorderableListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );

    await tester.drag(find.byType(ReorderableListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    final offset = scrollable().position.pixels;
    expect(offset, greaterThan(200));
    expect(find.text('1. amplayer - Retro Synth Demo'), findsNothing);

    // Pointer down focuses the list; moving focus away must keep the offset.
    await tester.tapAt(tester.getCenter(find.byType(ReorderableListView)));
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(scrollable().position.pixels, offset);
    expect(find.text('1. amplayer - Retro Synth Demo'), findsNothing);
  });

  test('probeTrackMetadata computes MP3 duration from MPEG frames', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_mp3_');
    addTearDown(() => dir.delete(recursive: true));
    // 100 CBR MPEG-1 Layer III frames: 128 kbps, 44.1 kHz, stereo, no padding.
    const frameLen = 417;
    const frames = 100;
    final bytes = Uint8List(frames * frameLen);
    for (var f = 0; f < frames; f++) {
      final o = f * frameLen;
      bytes[o] = 0xFF;
      bytes[o + 1] = 0xFB;
      bytes[o + 2] = 0x90;
      bytes[o + 3] = 0x00;
    }
    final file = File('${dir.path}/tone.mp3');
    await file.writeAsBytes(bytes);

    final meta = await probeTrackMetadata(file.path);
    expect(meta, isNotNull);
    expect(meta!.sampleRate, 44100);
    expect(meta.channels, 2);
    expect(meta.bitrate, 128);
    final expectedMs = frames * 1152 / 44100 * 1000;
    expect(meta.duration!.inMilliseconds, closeTo(expectedMs, 5));
  });
}

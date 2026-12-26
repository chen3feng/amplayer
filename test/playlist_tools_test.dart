import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/models/track.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/playlist_io.dart';
import 'package:amplayer/widgets/playlist_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

Track _track(
  String id,
  String title,
  String path, {
  String artist = 'Artist',
  Duration? duration,
}) {
  return Track(
    id: id,
    title: title,
    artist: artist,
    path: path,
    duration: duration,
  );
}

void main() {
  test('parsePlaylistEntries reads M3U EXTINF title and duration', () {
    final m3u =
        '#EXTM3U\n'
        '#EXTINF:65,Artist - Song\n'
        '/music/song.mp3\n'
        '#EXTINF:-1,No Length\n'
        'relative/track.flac\n'
        '/music/plain.mp3\n';
    final entries = parsePlaylistEntries(
      m3u,
      baseDir: '/playlists',
      fileName: 'a.m3u',
    );
    expect(entries, hasLength(3));
    expect(entries[0].path, p.normalize('/music/song.mp3'));
    expect(entries[0].title, 'Artist - Song');
    expect(entries[0].duration, const Duration(seconds: 65));
    expect(
      entries[1].path,
      p.normalize(p.join('/playlists', 'relative/track.flac')),
    );
    expect(entries[1].title, 'No Length');
    expect(entries[1].duration, isNull);
    expect(entries[2].title, isNull);
    expect(entries[2].duration, isNull);
    // The legacy path-only API stays compatible.
    expect(
      parsePlaylistContent(m3u, baseDir: '/playlists', fileName: 'a.m3u'),
      entries.map((e) => e.path).toList(),
    );
  });

  test('parsePlaylistEntries reads PLS Title and Length', () {
    final pls =
        '[playlist]\n'
        'File2=/music/b.mp3\n'
        'Title2=B Song\n'
        'Length2=90\n'
        'File1=/music/a.mp3\n'
        'Title1=A Song\n'
        'Length1=-1\n'
        'NumberOfEntries=2\n'
        'Version=2\n';
    final entries = parsePlaylistEntries(pls, fileName: 'x.pls');
    expect(entries, hasLength(2));
    expect(entries[0].path, p.normalize('/music/a.mp3'));
    expect(entries[0].title, 'A Song');
    expect(entries[0].duration, isNull);
    expect(entries[1].path, p.normalize('/music/b.mp3'));
    expect(entries[1].title, 'B Song');
    expect(entries[1].duration, const Duration(seconds: 90));
  });

  test('buildM3u and buildPls write relative paths on the same root', () {
    final root = p.rootPrefix(Directory.current.absolute.path);
    final baseDir = p.join(root, 'playlists');
    final track = Track(
      id: '1',
      title: 'Song',
      artist: 'Artist',
      path: p.join(root, 'music', 'song.mp3'),
      duration: const Duration(seconds: 65),
    );
    final builtM3u = buildM3u([track], baseDir: baseDir);
    expect(builtM3u, contains('\n../music/song.mp3\n'));
    final builtPls = buildPls([track], baseDir: baseDir);
    expect(builtPls, contains('File1=../music/song.mp3'));
    expect(builtPls, contains('Title1=Artist - Song'));
    expect(builtPls, contains('Length1=65'));

    // Round-trip resolves back to the original absolute path.
    final parsed = parsePlaylistEntries(
      builtM3u,
      baseDir: baseDir,
      fileName: 'a.m3u',
    );
    expect(p.equals(parsed.single.path, track.path), isTrue);
    expect(parsed.single.title, 'Artist - Song');
    expect(parsed.single.duration, const Duration(seconds: 65));
  });

  test('buildM3u keeps absolute paths across drives / roots', () {
    if (!Platform.isWindows) return; // POSIX has a single root.
    final track = Track(
      id: '1',
      title: 'Song',
      artist: 'Artist',
      path: r'D:\music\song.mp3',
    );
    final built = buildM3u([track], baseDir: r'C:\playlists');
    expect(built, contains(r'D:\music\song.mp3'));
    expect(built, isNot(contains('..')));
  });

  test('addEntries applies imported title and duration metadata', () async {
    final c = await _testController();
    c.clearPlaylist();
    c.addEntries([
      PlaylistEntry(
        path: '/music/01 - file_name.mp3',
        title: 'Artist - Imported Title',
        duration: const Duration(seconds: 120),
      ),
      PlaylistEntry(path: '/music/only_title.mp3', title: 'Only Title'),
    ]);
    expect(c.playlist, hasLength(2));
    expect(c.playlist[0].title, 'Imported Title');
    expect(c.playlist[0].artist, 'Artist');
    expect(c.playlist[0].duration, const Duration(seconds: 120));
    expect(c.playlist[1].title, 'Only Title');
  });

  test(
    'sortBy supports title, file name and path, keeping current track',
    () async {
      final c = await _testController();
      c.clearPlaylist();
      final a = _track('a', 'Zeta', '/music/zeta.mp3');
      final b = _track('b', 'Alpha', '/music/alpha.mp3');
      final d = _track('d', 'Beta', '/other/beta.mp3');
      c.playlist.addAll([a, b, d]);
      c.currentIndex = 2;
      c.selected
        ..clear()
        ..add(2);

      c.sortBy('title');
      expect(c.playlist.map((t) => t.title), ['Alpha', 'Beta', 'Zeta']);
      expect(c.currentTrack, same(d));
      expect(c.currentIndex, 1);
      expect(c.selected, {1});

      c.sortBy('filename');
      expect(c.playlist.map((t) => t.title), ['Alpha', 'Beta', 'Zeta']);
      expect(c.currentTrack, same(d));
      expect(c.currentIndex, 1);

      c.sortBy('path');
      expect(c.playlist.map((t) => t.title), ['Alpha', 'Zeta', 'Beta']);
      expect(c.currentTrack, same(d));
      expect(c.currentIndex, 2);
      expect(c.selected, {2});
    },
  );

  test('reversePlaylist reverses order and keeps current track', () async {
    final c = await _testController();
    c.clearPlaylist();
    final a = _track('a', 'A', '/music/a.mp3');
    final b = _track('b', 'B', '/music/b.mp3');
    final d = _track('d', 'C', '/music/c.mp3');
    c.playlist.addAll([a, b, d]);
    c.currentIndex = 0;
    c.selected
      ..clear()
      ..add(0)
      ..add(2);

    c.reversePlaylist();
    expect(c.playlist.map((t) => t.id), ['d', 'b', 'a']);
    expect(c.currentTrack, same(a));
    expect(c.currentIndex, 2);
    expect(c.selected, {0, 2});
  });

  test('shufflePlaylist keeps the current track and all entries', () async {
    final c = await _testController();
    c.clearPlaylist();
    final a = _track('a', 'A', '/music/a.mp3');
    final b = _track('b', 'B', '/music/b.mp3');
    final d = _track('d', 'C', '/music/c.mp3');
    c.playlist.addAll([a, b, d]);
    c.currentIndex = 1;
    c.selected
      ..clear()
      ..add(1);

    c.shufflePlaylist();
    expect(c.playlist, hasLength(3));
    expect(c.playlist.toSet(), {a, b, d});
    expect(c.currentTrack, same(b));
    expect(c.currentIndex, c.playlist.indexOf(b));
    expect(c.selected, {c.currentIndex});
  });

  test(
    'cropToSelected keeps selected entries and handles current track',
    () async {
      final c = await _testController();
      c.clearPlaylist();
      final a = _track('a', 'A', '/music/a.mp3');
      final b = _track('b', 'B', '/music/b.mp3');
      final d = _track('d', 'C', '/music/c.mp3');
      final e = _track('e', 'D', '/music/d.mp3');
      c.playlist.addAll([a, b, d, e]);
      c.currentIndex = 2;
      c.selected
        ..clear()
        ..add(1)
        ..add(2);

      expect(c.cropToSelected(), 2);
      expect(c.playlist.map((t) => t.id), ['b', 'd']);
      expect(c.currentTrack, same(d));
      expect(c.currentIndex, 1);
      expect(c.selected, {1});

      // When the current track is not selected it is removed and the first
      // kept entry becomes current.
      c.selectOnly(0);
      expect(c.cropToSelected(), 1);
      expect(c.playlist.map((t) => t.id), ['b']);
      expect(c.currentTrack, same(b));
      expect(c.currentIndex, 0);
      expect(c.playing, isTrue);
      // Nothing left to crop.
      expect(c.cropToSelected(), 0);
    },
  );

  test('removeMissingFiles removes missing entries and skips assets', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_missing_');
    addTearDown(() => dir.delete(recursive: true));
    final f1 = File(p.join(dir.path, 'one.mp3'));
    final f2 = File(p.join(dir.path, 'two.mp3'));
    await f1.writeAsBytes([0]);
    await f2.writeAsBytes([0]);

    final c = await _testController();
    c.clearPlaylist();
    final asset = Track.demo();
    final t1 = _track('1', 'One', f1.path);
    final t2 = _track('2', 'Two', f2.path);
    final m1 = _track('m1', 'Missing 1', p.join(dir.path, 'missing1.mp3'));
    final m2 = _track('m2', 'Missing 2', p.join(dir.path, 'missing2.mp3'));
    c.playlist.addAll([t1, m1, t2, m2, asset]);
    c.currentIndex = 1;
    c.selected
      ..clear()
      ..add(1);

    expect(c.missingFileIndices(), [1, 3]);
    expect(c.removeMissingFiles(), 2);
    expect(c.playlist.map((t) => t.id), ['1', '2', 'demo']);
    // The removed current track falls back to the same index.
    expect(c.currentIndex, 1);
    expect(c.currentTrack, same(t2));
    expect(c.selected, {1});
    expect(c.missingFileIndices(), isEmpty);
    expect(c.removeMissingFiles(), 0);

    // Removing a non-current entry preserves the current track and selection.
    c.playlist
      ..clear()
      ..addAll([t1, m1, t2]);
    c.currentIndex = 0;
    c.selected
      ..clear()
      ..add(0)
      ..add(2);
    expect(c.removeMissingFiles(), 1);
    expect(c.playlist.map((t) => t.id), ['1', '2']);
    expect(c.currentTrack, same(t1));
    expect(c.currentIndex, 0);
    expect(c.selected, {0, 1});
  });

  testWidgets('Playlist type-ahead jumps through matching titles', (
    tester,
  ) async {
    final c = await _testController();
    c.clearPlaylist();
    c.playlist.addAll([
      _track('1', 'Alpha', '/music/1.mp3', artist: 'Unknown Artist'),
      _track('2', 'Beta', '/music/2.mp3', artist: 'Unknown Artist'),
      _track('3', 'Alpine', '/music/3.mp3', artist: 'Unknown Artist'),
      _track('4', 'Another', '/music/4.mp3', artist: 'Unknown Artist'),
    ]);
    c.currentIndex = 0;
    c.selected
      ..clear()
      ..add(0);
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

    // Clicking a row focuses the list and plays it.
    await tester.tap(find.byKey(const ValueKey('track_1')));
    await tester.pump();
    expect(c.selected, {0});

    // 'a' jumps to the next match (Alpine).
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.selected, {2});
    // Repeating the same letter cycles through matches.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.selected, {3});
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.selected, {0});

    // After the idle timeout the buffer resets.
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pump();
    expect(c.selected, {1});

    // Multi-letter prefixes narrow the match and cycle from the cursor.
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(c.selected, {2});
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(c.selected, {0});

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Playlist shortcuts reverse, select edges, crop, remove missing and new',
    (tester) async {
      final c = await _testController();
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      final dir = Directory.systemTemp.createTempSync('amplayer_shortcuts_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final f1 = File(p.join(dir.path, 'one.mp3'));
      final f2 = File(p.join(dir.path, 'two.mp3'));
      f1.writeAsBytesSync([0]);
      f2.writeAsBytesSync([0]);

      c.clearPlaylist();
      c.playlist.addAll([
        _track('1', 'One', f1.path),
        _track('2', 'Two', f2.path),
        _track('3', 'Three', p.join(dir.path, 'missing.mp3')),
      ]);
      c.currentIndex = 0;
      c.selected
        ..clear()
        ..add(0);

      await tester.pumpWidget(AmplayerApp(controller: c));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      // Ctrl+Z / Ctrl+B select first / last.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pump();
      expect(c.selected, {2});
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.pump();
      expect(c.selected, {0});

      // Ctrl+R reverses the order, keeping the current track.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      expect(c.playlist.map((t) => t.id), ['3', '2', '1']);
      expect(c.currentTrack?.id, '1');
      expect(c.currentIndex, 2);

      // Ctrl+Shift+R randomizes the order.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(c.playlist, hasLength(3));
      expect(c.currentTrack?.id, '1');
      expect(c.currentIndex, c.playlist.indexOf(c.currentTrack!));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

      // Alt+Delete asks for confirmation and removes the missing file.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('REMOVE MISSING FILES'), findsOneWidget);
      expect(find.textContaining('Remove 1 missing file'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.playlist.any((t) => t.id == '3'), isFalse);
      expect(c.playlist, hasLength(2));

      // Ctrl+Delete crops to the selected entries after confirmation.
      final oneIdx = c.playlist.indexWhere((t) => t.id == '1');
      c.selectOnly(oneIdx);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('CROP PLAYLIST'), findsOneWidget);
      await tester.tap(find.text('Crop'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.playlist.map((t) => t.id), ['1']);
      expect(c.currentTrack?.id, '1');

      // Ctrl+N clears the playlist after confirmation.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('NEW PLAYLIST'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.playlist, isEmpty);
    },
  );
}

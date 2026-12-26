import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/format.dart';
import 'package:amplayer/utils/history_store.dart';
import 'package:amplayer/widgets/main_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

HistoryEntry _hist(String path, int ms, {String? title, String? artist}) =>
    HistoryEntry(
      path: path,
      title: title ?? 'Title $ms',
      artist: artist ?? 'Artist',
      timestamp: DateTime.fromMillisecondsSinceEpoch(ms),
    );

BookmarkEntry _bm(String path, int ms, {String? title, String? artist}) =>
    BookmarkEntry(
      path: path,
      title: title ?? 'Title',
      artist: artist ?? 'Artist',
      addedAt: DateTime.fromMillisecondsSinceEpoch(ms),
    );

void main() {
  group('HistoryStore', () {
    test('history encodes and decodes newest first', () {
      final entries = [
        _hist('/music/b.mp3', 2000, title: 'B', artist: 'Two'),
        _hist('/music/a.mp3', 1000, title: 'A', artist: 'One'),
      ];
      final decoded = HistoryStore.decodeHistory(
        HistoryStore.encodeHistory(entries),
      );
      expect(decoded, hasLength(2));
      expect(decoded[0].path, '/music/b.mp3');
      expect(decoded[0].title, 'B');
      expect(decoded[0].artist, 'Two');
      expect(decoded[0].timestamp.millisecondsSinceEpoch, 2000);
      expect(decoded[1].path, '/music/a.mp3');
      expect(decoded[1].timestamp.millisecondsSinceEpoch, 1000);
      expect(decoded[0].displayTitle, 'Two - B');
    });

    test('decode tolerates corrupt data and skips invalid entries', () {
      expect(HistoryStore.decodeHistory(null), isEmpty);
      expect(HistoryStore.decodeHistory(''), isEmpty);
      expect(HistoryStore.decodeHistory('not json'), isEmpty);
      expect(HistoryStore.decodeHistory('{"path":"x"}'), isEmpty);
      final mixed = jsonEncode([
        _hist('/music/ok.mp3', 1234).toJson(),
        {'path': '', 'timestamp': 1},
        {'path': '/music/no-ts.mp3'},
        'garbage',
        {'path': 42, 'timestamp': 1},
      ]);
      final decoded = HistoryStore.decodeHistory(mixed);
      expect(decoded, hasLength(1));
      expect(decoded.single.path, '/music/ok.mp3');
    });

    test('record suppresses consecutive duplicate paths', () {
      final list = <HistoryEntry>[];
      HistoryStore.record(list, _hist('/music/a.mp3', 1, title: 'Old'));
      HistoryStore.record(list, _hist('/music/a.mp3', 2, title: 'New'));
      expect(list, hasLength(1));
      expect(list.single.title, 'New');
      expect(list.single.timestamp.millisecondsSinceEpoch, 2);

      // A different path in between allows the same path again.
      HistoryStore.record(list, _hist('/music/b.mp3', 3));
      HistoryStore.record(list, _hist('/music/a.mp3', 4));
      expect(list.map((e) => e.path), [
        '/music/a.mp3',
        '/music/b.mp3',
        '/music/a.mp3',
      ]);
    });

    test('record caps the history length', () {
      final list = <HistoryEntry>[];
      for (var i = 0; i < HistoryStore.maxHistoryEntries + 5; i++) {
        HistoryStore.record(list, _hist('/music/$i.mp3', i));
      }
      expect(list, hasLength(HistoryStore.maxHistoryEntries));
      expect(list.first.path, '/music/204.mp3');
      expect(list.last.path, '/music/5.mp3');
    });

    test('record respects a custom cap', () {
      final list = <HistoryEntry>[];
      for (var i = 0; i < 5; i++) {
        HistoryStore.record(list, _hist('/music/$i.mp3', i), cap: 3);
      }
      expect(list.map((e) => e.path), [
        '/music/4.mp3',
        '/music/3.mp3',
        '/music/2.mp3',
      ]);
    });

    test('bookmarks encode, decode and toggle', () {
      final list = <BookmarkEntry>[];
      expect(
        HistoryStore.toggleBookmark(
          list,
          _bm('/music/a.mp3', 100, title: 'A', artist: 'One'),
        ),
        isTrue,
      );
      expect(
        HistoryStore.toggleBookmark(list, _bm('/music/b.mp3', 200)),
        isTrue,
      );
      expect(list.map((b) => b.path), ['/music/b.mp3', '/music/a.mp3']);
      expect(HistoryStore.isBookmarked(list, '/music/a.mp3'), isTrue);
      expect(HistoryStore.isBookmarked(list, '/music/c.mp3'), isFalse);

      // Toggling an existing path removes it.
      expect(
        HistoryStore.toggleBookmark(list, _bm('/music/a.mp3', 300)),
        isFalse,
      );
      expect(list.map((b) => b.path), ['/music/b.mp3']);

      final decoded = HistoryStore.decodeBookmarks(
        HistoryStore.encodeBookmarks(list),
      );
      expect(decoded, hasLength(1));
      expect(decoded.single.path, '/music/b.mp3');
      expect(decoded.single.addedAt.millisecondsSinceEpoch, 200);
      expect(decoded.single.displayTitle, 'Artist - Title');
    });

    test('decodeBookmarks tolerates corrupt data', () {
      expect(HistoryStore.decodeBookmarks(null), isEmpty);
      expect(HistoryStore.decodeBookmarks('{oops'), isEmpty);
      final mixed = jsonEncode([
        {'path': '/music/ok.mp3', 'addedAt': 5, 'title': 'T', 'artist': 'A'},
        {'path': '/music/bad.mp3', 'addedAt': 'yesterday'},
      ]);
      final decoded = HistoryStore.decodeBookmarks(mixed);
      expect(decoded, hasLength(1));
      expect(decoded.single.title, 'T');
    });

    test('isPathMissing treats asset paths as present', () {
      expect(HistoryStore.isAssetPath('assets/demo_retro.wav'), isTrue);
      expect(HistoryStore.isPathMissing('assets/demo_retro.wav'), isFalse);
      expect(HistoryStore.isPathMissing('/definitely/not/here.mp3'), isTrue);
    });

    test('fmtTimestamp formats local wall-clock time', () {
      final t = DateTime(2026, 1, 2, 3, 4);
      expect(fmtTimestamp(t), '2026-01-02 03:04');
    });
  });

  group('PlayerController history', () {
    test('records tracks when playback starts', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.addFiles([
        '/music/Artist One - Alpha.mp3',
        '/music/Artist Two - Beta.mp3',
      ]);
      expect(c.history, isEmpty);

      await c.playIndex(1);
      expect(c.history, hasLength(1));
      expect(c.history.first.path, '/music/Artist One - Alpha.mp3');
      expect(c.history.first.title, 'Alpha');
      expect(c.history.first.artist, 'Artist One');

      // Playing the same track again does not duplicate the head entry.
      await c.playIndex(1);
      expect(c.history, hasLength(1));

      // Switching tracks prepends the new one.
      await c.playIndex(2);
      expect(c.history.map((e) => e.path), [
        '/music/Artist Two - Beta.mp3',
        '/music/Artist One - Alpha.mp3',
      ]);

      // Importing / probing metadata does not record history.
      c.addFiles(['/music/Artist Three - Gamma.mp3']);
      await Future<void>.delayed(Duration.zero);
      expect(c.history, hasLength(2));
    });

    test('history persists across controller reloads', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      await c.playIndex(0);
      expect(c.history.single.path, 'assets/demo_retro.wav');

      final c2 = PlayerController(prefs, bindAudio: false);
      expect(c2.history, hasLength(1));
      expect(c2.history.single.title, 'Retro Synth Demo');
      expect(c2.history.single.artist, 'amplayer');
      c.dispose();
      c2.dispose();
    });

    test('removeHistoryAt and clearHistory persist', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      c.addFiles(['/music/A.mp3', '/music/B.mp3']);
      await c.playIndex(1);
      await c.playIndex(2);
      expect(c.history, hasLength(2));

      c.removeHistoryAt(0);
      expect(c.history.single.path, '/music/A.mp3');
      expect(
        HistoryStore.decodeHistory(
          prefs.getString(HistoryStore.historyPrefsKey),
        ),
        hasLength(1),
      );

      c.clearHistory();
      expect(c.history, isEmpty);
      expect(
        HistoryStore.decodeHistory(
          prefs.getString(HistoryStore.historyPrefsKey),
        ),
        isEmpty,
      );
    });

    test('playEntry adds missing track to playlist and plays it', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_hist_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/Artist - Song.mp3');
      await file.writeAsBytes(const []);

      final c = await _testController();
      addTearDown(c.dispose);
      final before = c.playlist.length;
      final ok = await c.playEntry(
        path: file.path,
        title: 'Song',
        artist: 'Artist',
      );
      expect(ok, isTrue);
      expect(c.playlist.length, before + 1);
      expect(c.playing, isTrue);
      expect(c.currentTrack!.path, file.path);
      expect(c.currentTrack!.title, 'Song');
      expect(c.currentTrack!.artist, 'Artist');
      expect(c.history.first.path, file.path);

      // A second play reuses the existing playlist entry.
      final ok2 = await c.playEntry(
        path: file.path,
        title: 'Song',
        artist: 'Artist',
      );
      expect(ok2, isTrue);
      expect(c.playlist.length, before + 1);
    });

    test('playEntry handles dead paths gracefully', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      final before = c.playlist.length;
      final ok = await c.playEntry(
        path: '/music/gone - Missing.mp3',
        title: 'Missing',
        artist: 'Gone',
      );
      expect(ok, isFalse);
      expect(c.playlist.length, before);
      expect(c.lastError, contains('File not found'));
    });

    test('addEntryToPlaylist dedupes by normalised path', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      final before = c.playlist.length;
      expect(
        c.addEntryToPlaylist(
          path: '/music/Artist - Song.mp3',
          title: 'Song',
          artist: 'Artist',
        ),
        isTrue,
      );
      expect(c.playlist.length, before + 1);
      expect(
        c.addEntryToPlaylist(
          path: '/music/Artist - Song.mp3',
          title: 'Song',
          artist: 'Artist',
        ),
        isFalse,
      );
      expect(c.playlist.length, before + 1);
      expect(c.playlist.last.title, 'Song');
    });
  });

  group('PlayerController bookmarks', () {
    test('toggles bookmark for current track and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      await c.playIndex(0);
      expect(c.isCurrentTrackBookmarked, isFalse);

      expect(c.toggleCurrentTrackBookmark(), isTrue);
      expect(c.isCurrentTrackBookmarked, isTrue);
      expect(c.bookmarks.single.path, 'assets/demo_retro.wav');
      expect(c.bookmarks.single.title, 'Retro Synth Demo');
      expect(c.isPathBookmarked('assets/demo_retro.wav'), isTrue);

      final c2 = PlayerController(prefs, bindAudio: false);
      expect(c2.isCurrentTrackBookmarked, isTrue);
      expect(c2.bookmarks, hasLength(1));

      expect(c2.toggleCurrentTrackBookmark(), isFalse);
      expect(c2.isCurrentTrackBookmarked, isFalse);
      expect(c2.bookmarks, isEmpty);

      c.dispose();
      c2.dispose();
    });

    test('removeBookmarkAt persists', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      c.addFiles(['/music/A.mp3', '/music/B.mp3']);
      await c.playIndex(1);
      c.toggleCurrentTrackBookmark();
      await c.playIndex(2);
      c.toggleCurrentTrackBookmark();
      expect(c.bookmarks, hasLength(2));

      c.removeBookmarkAt(0);
      expect(c.bookmarks.single.path, '/music/A.mp3');
      expect(
        HistoryStore.decodeBookmarks(
          prefs.getString(HistoryStore.bookmarksPrefsKey),
        ),
        hasLength(1),
      );
    });
  });

  group('History & bookmarks UI', () {
    testWidgets('Ctrl+H opens history dialog and Ctrl+Shift+H bookmarks', (
      tester,
    ) async {
      final c = await _testController();
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      await c.playIndex(0);
      await tester.pumpWidget(AmplayerApp(controller: c));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('PLAY HISTORY'), findsOneWidget);
      expect(find.text('amplayer - Retro Synth Demo'), findsOneWidget);
      expect(find.text('1 TRACKS'), findsOneWidget);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

      // Tapping an entry plays it and closes the dialog.
      await tester.tap(find.text('amplayer - Retro Synth Demo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('PLAY HISTORY'), findsNothing);
      expect(c.playing, isTrue);

      // Ctrl+Shift+H toggles a bookmark for the current track.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(c.isCurrentTrackBookmarked, isTrue);
      expect(c.bookmarks.single.path, 'assets/demo_retro.wav');
    });

    testWidgets('Main menu opens History and Bookmarks dialogs', (
      tester,
    ) async {
      final c = await _testController();
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      await c.playIndex(0);
      c.toggleCurrentTrackBookmark();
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
      expect(find.text('History...'), findsOneWidget);
      expect(find.text('Bookmarks...'), findsOneWidget);
      expect(find.text('Bookmark current track'), findsOneWidget);

      await tester.ensureVisible(find.text('Bookmarks...'));
      await tester.pump();
      await tester.tap(find.text('Bookmarks...'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('BOOKMARKS'), findsOneWidget);
      expect(find.text('amplayer - Retro Synth Demo'), findsOneWidget);
      expect(find.text('1 BOOKMARKS'), findsOneWidget);

      // Remove the bookmark from the dialog.
      await tester.tap(find.byTooltip('Remove bookmark'));
      await tester.pump();
      expect(c.bookmarks, isEmpty);
      expect(find.text('No bookmarks yet'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('BOOKMARKS'), findsNothing);

      // History dialog via menu.
      await tester.tap(find.byTooltip('Main menu').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('History...'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('PLAY HISTORY'), findsOneWidget);
      expect(find.text('Clear All'), findsOneWidget);
      await tester.tap(find.text('Clear All'));
      await tester.pump();
      expect(c.history, isEmpty);
      expect(find.text('No recently played tracks'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('History dialog reports dead paths gracefully', (tester) async {
      final c = await _testController();
      c.addFiles(['/music/Artist - Missing.mp3']);
      await c.playIndex(1);
      expect(c.history.single.path, '/music/Artist - Missing.mp3');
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
      await tester.ensureVisible(find.text('History...'));
      await tester.pump();
      await tester.tap(find.text('History...'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('MISSING'), findsOneWidget);

      await tester.tap(find.text('Artist - Missing'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('PLAY HISTORY'), findsOneWidget);
      expect(find.textContaining('File not found'), findsWidgets);

      // Let the transient error timer expire before the test ends.
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.text('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('PLAY HISTORY'), findsNothing);
    });
  });
}

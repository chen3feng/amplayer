import 'dart:convert';
import 'dart:io';

import 'stream_url.dart';

/// Shared behaviour for persisted track references (history and bookmarks).
abstract class SavedTrack {
  const SavedTrack();

  String get path;
  String get title;
  String get artist;

  /// When the entry was recorded (play time for history, add time for
  /// bookmarks).
  DateTime get recordedAt;

  String get displayTitle {
    final t = title.trim().isEmpty ? path : title;
    if (artist.isEmpty || artist == 'Unknown Artist') return t;
    return '$artist - $t';
  }
}

/// A track that was actually played, stored in the recent-history list.
class HistoryEntry extends SavedTrack {
  @override
  final String path;
  @override
  final String title;
  @override
  final String artist;
  final DateTime timestamp;

  const HistoryEntry({
    required this.path,
    required this.title,
    required this.artist,
    required this.timestamp,
  });

  @override
  DateTime get recordedAt => timestamp;

  Map<String, dynamic> toJson() => {
    'path': path,
    'title': title,
    'artist': artist,
    'timestamp': timestamp.millisecondsSinceEpoch,
  };

  static HistoryEntry? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final path = json['path'];
    final ts = json['timestamp'];
    if (path is! String || path.isEmpty || ts is! num) return null;
    return HistoryEntry(
      path: path,
      title: json['title'] is String ? json['title'] as String : '',
      artist: json['artist'] is String ? json['artist'] as String : '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(ts.toInt()),
    );
  }
}

/// A bookmarked track.
class BookmarkEntry extends SavedTrack {
  @override
  final String path;
  @override
  final String title;
  @override
  final String artist;
  final DateTime addedAt;

  const BookmarkEntry({
    required this.path,
    required this.title,
    required this.artist,
    required this.addedAt,
  });

  @override
  DateTime get recordedAt => addedAt;

  Map<String, dynamic> toJson() => {
    'path': path,
    'title': title,
    'artist': artist,
    'addedAt': addedAt.millisecondsSinceEpoch,
  };

  static BookmarkEntry? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final path = json['path'];
    final ts = json['addedAt'];
    if (path is! String || path.isEmpty || ts is! num) return null;
    return BookmarkEntry(
      path: path,
      title: json['title'] is String ? json['title'] as String : '',
      artist: json['artist'] is String ? json['artist'] as String : '',
      addedAt: DateTime.fromMillisecondsSinceEpoch(ts.toInt()),
    );
  }
}

/// Serialization, capping and lookup logic for recent history and bookmarks.
///
/// Both lists are ordered newest first.
class HistoryStore {
  HistoryStore._();

  static const int maxHistoryEntries = 200;
  static const String historyPrefsKey = 'playHistory';
  static const String bookmarksPrefsKey = 'bookmarks';

  /// Built-in asset tracks use an `assets/...` path instead of a real file.
  static bool isAssetPath(String path) => path.startsWith('assets/');

  /// Whether a saved path no longer points at an existing file. Stream URLs
  /// are never considered missing.
  static bool isPathMissing(String path) =>
      !isStreamUrl(path) && !isAssetPath(path) && !File(path).existsSync();

  /// Normalised key for comparing paths (case-insensitive on Windows/macOS).
  /// Stream URLs are kept verbatim because URL paths are case-sensitive.
  static String pathKey(String path) {
    if (isStreamUrl(path)) return path;
    var key = path.replaceAll('\\', '/');
    if (Platform.isWindows || Platform.isMacOS) {
      key = key.toLowerCase();
    }
    return key;
  }

  static List<HistoryEntry> decodeHistory(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return [for (final e in list) ?HistoryEntry.tryFromJson(e)];
    } catch (_) {
      return [];
    }
  }

  static String encodeHistory(List<HistoryEntry> entries) =>
      jsonEncode(entries.map((e) => e.toJson()).toList());

  /// Inserts [entry] at the front of [entries], replacing the head when the
  /// same path was just played (so consecutive plays don't pile up) and
  /// trimming the list to [cap] entries.
  static void record(
    List<HistoryEntry> entries,
    HistoryEntry entry, {
    int cap = maxHistoryEntries,
  }) {
    if (entries.isNotEmpty &&
        pathKey(entries.first.path) == pathKey(entry.path)) {
      entries[0] = entry;
    } else {
      entries.insert(0, entry);
    }
    if (entries.length > cap) {
      entries.removeRange(cap, entries.length);
    }
  }

  static List<BookmarkEntry> decodeBookmarks(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return [for (final e in list) ?BookmarkEntry.tryFromJson(e)];
    } catch (_) {
      return [];
    }
  }

  static String encodeBookmarks(List<BookmarkEntry> entries) =>
      jsonEncode(entries.map((e) => e.toJson()).toList());

  static bool isBookmarked(List<BookmarkEntry> bookmarks, String path) {
    final key = pathKey(path);
    return bookmarks.any((b) => pathKey(b.path) == key);
  }

  /// Adds [entry] if its path is not bookmarked, removes it otherwise.
  /// Returns true when the path is now bookmarked.
  static bool toggleBookmark(
    List<BookmarkEntry> bookmarks,
    BookmarkEntry entry,
  ) {
    final key = pathKey(entry.path);
    final index = bookmarks.indexWhere((b) => pathKey(b.path) == key);
    if (index >= 0) {
      bookmarks.removeAt(index);
      return false;
    }
    bookmarks.insert(0, entry);
    return true;
  }
}

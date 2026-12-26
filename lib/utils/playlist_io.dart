import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/track.dart';
import 'stream_url.dart';

/// One entry parsed from an M3U / M3U8 / PLS playlist.
class PlaylistEntry {
  /// Resolved file path or HTTP(S) stream URL.
  final String path;

  /// Title from an M3U `#EXTINF` line or a PLS `TitleN=` key, if present.
  final String? title;

  /// Duration from an M3U `#EXTINF` line or a PLS `LengthN=` key, if known.
  final Duration? duration;

  const PlaylistEntry({required this.path, this.title, this.duration});

  /// Whether this entry points at an internet radio stream.
  bool get isStream => isStreamUrl(path);
}

/// Whether a parsed playlist entry should be kept on import: HTTP(S) stream
/// URLs are always kept, local files only when they exist.
bool isPlaylistEntryAvailable(
  PlaylistEntry entry, {
  bool Function(String path)? fileExists,
}) {
  if (entry.isStream) return true;
  return (fileExists ?? (path) => File(path).existsSync())(entry.path);
}

/// Parses an M3U / M3U8 / PLS playlist and returns resolved file paths.
///
/// Relative entries are resolved against [baseDir] (the playlist's folder).
/// Entries that point at missing files are kept as-is; callers decide what to
/// do with them.
List<String> parsePlaylistContent(
  String content, {
  String? baseDir,
  String? fileName,
}) {
  return parsePlaylistEntries(
    content,
    baseDir: baseDir,
    fileName: fileName,
  ).map((e) => e.path).toList();
}

/// Parses an M3U / M3U8 / PLS playlist into entries with path, title and
/// duration metadata. Relative entries are resolved against [baseDir].
List<PlaylistEntry> parsePlaylistEntries(
  String content, {
  String? baseDir,
  String? fileName,
}) {
  final ext = fileName == null ? '' : p.extension(fileName).toLowerCase();
  final head = content.trimLeft().toLowerCase();
  if (ext == '.pls' || head.startsWith('[playlist]')) {
    return _parsePls(content, baseDir);
  }
  return _parseM3u(content, baseDir);
}

List<PlaylistEntry> _parseM3u(String content, String? baseDir) {
  final out = <PlaylistEntry>[];
  String? pendingTitle;
  Duration? pendingDuration;
  for (var line in content.split(RegExp(r'\r?\n'))) {
    line = line.replaceAll('﻿', '').trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF:')) {
      final info = _parseExtinf(line.substring('#EXTINF:'.length));
      pendingTitle = info.title;
      pendingDuration = info.duration;
      continue;
    }
    if (line.startsWith('#')) continue;
    final resolved = resolvePlaylistEntry(line, baseDir);
    if (resolved.isNotEmpty) {
      out.add(
        PlaylistEntry(
          path: resolved,
          title: pendingTitle,
          duration: pendingDuration,
        ),
      );
    }
    pendingTitle = null;
    pendingDuration = null;
  }
  return out;
}

/// Parses the payload of an `#EXTINF:<seconds>,<title>` line.
({String? title, Duration? duration}) _parseExtinf(String payload) {
  final comma = payload.indexOf(',');
  final secPart = (comma >= 0 ? payload.substring(0, comma) : payload).trim();
  final titlePart = comma >= 0 ? payload.substring(comma + 1).trim() : '';
  final secs = int.tryParse(secPart);
  final duration = secs != null && secs > 0 ? Duration(seconds: secs) : null;
  return (title: titlePart.isEmpty ? null : titlePart, duration: duration);
}

List<PlaylistEntry> _parsePls(String content, String? baseDir) {
  final files = <int, String>{};
  final titles = <int, String>{};
  final lengths = <int, int>{};
  for (var line in content.split(RegExp(r'\r?\n'))) {
    line = line.trim();
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim().toLowerCase();
    final value = line.substring(eq + 1).trim();
    if (key.startsWith('file')) {
      final n = int.tryParse(key.substring(4));
      if (n == null || value.isEmpty) continue;
      files[n] = value;
    } else if (key.startsWith('title')) {
      final n = int.tryParse(key.substring(5));
      if (n == null || value.isEmpty) continue;
      titles[n] = value;
    } else if (key.startsWith('length')) {
      final n = int.tryParse(key.substring(6));
      if (n == null) continue;
      final secs = int.tryParse(value);
      if (secs == null) continue;
      lengths[n] = secs;
    }
  }
  final keys = files.keys.toList()..sort();
  final out = <PlaylistEntry>[];
  for (final k in keys) {
    final resolved = resolvePlaylistEntry(files[k]!, baseDir);
    if (resolved.isEmpty) continue;
    final secs = lengths[k];
    out.add(
      PlaylistEntry(
        path: resolved,
        title: titles[k],
        duration: secs != null && secs > 0 ? Duration(seconds: secs) : null,
      ),
    );
  }
  return out;
}

/// Resolves a single playlist entry (absolute path, relative path, file URI or
/// HTTP(S) stream URL).
String resolvePlaylistEntry(String entry, String? baseDir) {
  var s = entry.trim();
  if (s.isEmpty) return '';
  if (isStreamUrl(s)) return s;
  if (s.toLowerCase().startsWith('file://')) {
    try {
      s = Uri.parse(s).toFilePath();
    } catch (_) {
      // Keep the raw string.
    }
  }
  if (p.isAbsolute(s)) return p.normalize(s);
  if (baseDir != null && baseDir.isNotEmpty) {
    final normalized = s.replaceAll('\\', p.separator);
    return p.normalize(p.join(baseDir, normalized));
  }
  return s;
}

/// Returns the path to write into an exported playlist.
///
/// Stream URLs and asset tracks are written unchanged; paths that live on the
/// same drive / root as [baseDir] are written relative to it; everything else
/// stays absolute.
String exportPlaylistPath(
  String trackPath,
  String? baseDir, {
  bool isAsset = false,
}) {
  if (isAsset || isStreamUrl(trackPath)) return trackPath;
  if (baseDir == null || baseDir.isEmpty) return trackPath;
  if (!p.isAbsolute(trackPath) || !p.isAbsolute(baseDir)) return trackPath;
  final trackRoot = p.rootPrefix(trackPath).toLowerCase();
  final baseRoot = p.rootPrefix(baseDir).toLowerCase();
  if (trackRoot != baseRoot) return trackPath;
  return p.relative(trackPath, from: baseDir).replaceAll('\\', '/');
}

/// Builds a Winamp-compatible extended M3U playlist from [tracks].
///
/// When [baseDir] is given, entries on the same drive / root are written
/// relative to it.
String buildM3u(List<Track> tracks, {String? baseDir}) {
  final b = StringBuffer('#EXTM3U\n');
  for (final t in tracks) {
    final secs = t.duration?.inSeconds ?? -1;
    b.writeln('#EXTINF:$secs,${t.displayTitle}');
    b.writeln(exportPlaylistPath(t.path, baseDir, isAsset: t.isAsset));
  }
  return b.toString();
}

/// Builds a PLS playlist from [tracks].
///
/// When [baseDir] is given, entries on the same drive / root are written
/// relative to it.
String buildPls(List<Track> tracks, {String? baseDir}) {
  final b = StringBuffer('[playlist]\n');
  for (var i = 0; i < tracks.length; i++) {
    final t = tracks[i];
    final n = i + 1;
    final secs = t.duration?.inSeconds ?? -1;
    b.writeln(
      'File$n=${exportPlaylistPath(t.path, baseDir, isAsset: t.isAsset)}',
    );
    b.writeln('Title$n=${t.displayTitle}');
    b.writeln('Length$n=$secs');
  }
  b.writeln('NumberOfEntries=${tracks.length}');
  b.writeln('Version=2');
  return b.toString();
}

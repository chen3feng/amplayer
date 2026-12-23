import 'package:path/path.dart' as p;

import '../models/track.dart';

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
  final ext = fileName == null ? '' : p.extension(fileName).toLowerCase();
  final head = content.trimLeft().toLowerCase();
  if (ext == '.pls' || head.startsWith('[playlist]')) {
    return _parsePls(content, baseDir);
  }
  return _parseM3u(content, baseDir);
}

List<String> _parseM3u(String content, String? baseDir) {
  final out = <String>[];
  for (var line in content.split(RegExp(r'\r?\n'))) {
    line = line.replaceAll('﻿', '').trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final resolved = resolvePlaylistEntry(line, baseDir);
    if (resolved.isNotEmpty) out.add(resolved);
  }
  return out;
}

List<String> _parsePls(String content, String? baseDir) {
  final entries = <int, String>{};
  for (var line in content.split(RegExp(r'\r?\n'))) {
    line = line.trim();
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim().toLowerCase();
    if (!key.startsWith('file')) continue;
    final n = int.tryParse(key.substring(4));
    if (n == null) continue;
    final value = line.substring(eq + 1).trim();
    if (value.isEmpty) continue;
    entries[n] = value;
  }
  final keys = entries.keys.toList()..sort();
  final out = <String>[];
  for (final k in keys) {
    final resolved = resolvePlaylistEntry(entries[k]!, baseDir);
    if (resolved.isNotEmpty) out.add(resolved);
  }
  return out;
}

/// Resolves a single playlist entry (absolute path, relative path or file URI).
String resolvePlaylistEntry(String entry, String? baseDir) {
  var s = entry.trim();
  if (s.isEmpty) return '';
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

/// Builds a Winamp-compatible extended M3U playlist from [tracks].
String buildM3u(List<Track> tracks) {
  final b = StringBuffer('#EXTM3U\n');
  for (final t in tracks) {
    final secs = t.duration?.inSeconds ?? -1;
    b.writeln('#EXTINF:$secs,${t.displayTitle}');
    b.writeln(t.path);
  }
  return b.toString();
}

/// Builds a PLS playlist from [tracks].
String buildPls(List<Track> tracks) {
  final b = StringBuffer('[playlist]\n');
  for (var i = 0; i < tracks.length; i++) {
    final t = tracks[i];
    final n = i + 1;
    final secs = t.duration?.inSeconds ?? -1;
    b.writeln('File$n=${t.path}');
    b.writeln('Title$n=${t.displayTitle}');
    b.writeln('Length$n=$secs');
  }
  b.writeln('NumberOfEntries=${tracks.length}');
  b.writeln('Version=2');
  return b.toString();
}

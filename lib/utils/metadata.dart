import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../models/track.dart';

/// Reads tags, stream properties and duration for [path] off the UI isolate.
///
/// Never throws: returns `null` when the file is missing, unreadable or of an
/// unsupported format.
Future<TrackMetadata?> probeTrackMetadata(String path) async {
  try {
    return await Isolate.run(() => _probeSync(path));
  } catch (_) {
    return null;
  }
}

TrackMetadata? _probeSync(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;

  String? title;
  String? artist;
  String? album;
  String? genre;
  int? year;
  int? bitrate;
  int? sampleRate;
  int? channels;
  Duration? duration;

  try {
    final m = readMetadata(file, getImage: false);
    title = _clean(m.title);
    artist = _clean(m.artist);
    album = _clean(m.album);
    if (m.genres.isNotEmpty) genre = _clean(m.genres.first);
    final y = m.year?.year;
    if (y != null && y > 0) year = y;
    if (m.bitrate != null && m.bitrate! > 0) {
      bitrate = (m.bitrate! / 1000).round();
    }
    if (m.sampleRate != null && m.sampleRate! > 0) sampleRate = m.sampleRate;
    if (m.duration != null && m.duration! > Duration.zero) duration = m.duration;
  } catch (_) {
    // No parser or malformed tag: still try the header probe below.
  }

  try {
    channels = _probeChannels(file);
  } catch (_) {
    // Ignore.
  }

  final meta = TrackMetadata(
    title: title,
    artist: artist,
    album: album,
    genre: genre,
    year: year,
    bitrate: bitrate,
    sampleRate: sampleRate,
    channels: channels,
    duration: duration,
  );
  return meta.isEmpty ? null : meta;
}

String? _clean(String? s) {
  final v = s?.replaceAll('\u0000', '').trim();
  return (v == null || v.isEmpty) ? null : v;
}

String _ascii(Uint8List b, int off, int len) {
  if (off + len > b.length) return '';
  return String.fromCharCodes(b.sublist(off, off + len));
}

int _u16le(Uint8List b, int o) => b[o] | (b[o + 1] << 8);

int _u32le(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

int _indexOfBytes(Uint8List b, List<int> needle, [int start = 0]) {
  final last = b.length - needle.length;
  outer:
  for (var i = start; i <= last; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (b[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}

/// Best-effort channel count from the container/codec header.
int? _probeChannels(File file) {
  RandomAccessFile? raf;
  try {
    raf = file.openSync();
    final head = raf.readSync(64 * 1024);
    if (head.length < 16) return null;

    // WAV / RIFF
    if (_ascii(head, 0, 4) == 'RIFF' && _ascii(head, 8, 4) == 'WAVE') {
      var off = 12;
      while (off + 8 <= head.length) {
        final id = _ascii(head, off, 4);
        final size = _u32le(head, off + 4);
        if (id == 'fmt ') {
          if (off + 12 > head.length) return null;
          final ch = _u16le(head, off + 10);
          return ch > 0 ? ch : null;
        }
        if (size < 0) break;
        off += 8 + size + (size.isOdd ? 1 : 0);
      }
      return null;
    }

    // FLAC: STREAMINFO starts at byte 8; channels live in byte 20 (3 bits + 1).
    if (_ascii(head, 0, 4) == 'fLaC') {
      if (head.length < 21) return null;
      return ((head[20] >> 1) & 0x07) + 1;
    }

    // Ogg Vorbis / Opus
    if (_ascii(head, 0, 4) == 'OggS') {
      final vorbis = _indexOfBytes(head, const [1, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73]);
      if (vorbis >= 0 && vorbis + 12 <= head.length) {
        final ch = head[vorbis + 11];
        return ch > 0 ? ch : null;
      }
      final opus = _indexOfBytes(head, 'OpusHead'.codeUnits);
      if (opus >= 0 && opus + 10 <= head.length) {
        final ch = head[opus + 9];
        return ch > 0 ? ch : null;
      }
      return null;
    }

    // MP3: skip an ID3v2 tag, then read the channel mode of the first frame.
    var off = 0;
    if (_ascii(head, 0, 3) == 'ID3' && head.length >= 10) {
      final size = ((head[6] & 0x7F) << 21) |
          ((head[7] & 0x7F) << 14) |
          ((head[8] & 0x7F) << 7) |
          (head[9] & 0x7F);
      off = 10 + size;
      if ((head[5] & 0x10) != 0) off += 10; // footer
    }
    for (var i = off; i + 4 <= head.length; i++) {
      if (head[i] != 0xFF || (head[i + 1] & 0xE0) != 0xE0) continue;
      final version = (head[i + 1] >> 3) & 3; // 0=2.5, 2=2, 3=1; 1 reserved
      final layer = (head[i + 1] >> 1) & 3; // 0 reserved
      final bitrateIdx = (head[i + 2] >> 4) & 0xF;
      final srIdx = (head[i + 2] >> 2) & 3;
      if (version == 1 ||
          layer == 0 ||
          bitrateIdx == 0 ||
          bitrateIdx == 15 ||
          srIdx == 3) {
        continue;
      }
      final mode = (head[i + 3] >> 6) & 3;
      return mode == 3 ? 1 : 2;
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

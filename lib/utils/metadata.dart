import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../models/track.dart';
import 'text_encoding.dart';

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

  // Raw ID3 tags are parsed here as well so legacy GBK / Big5 / mislabeled
  // UTF-8 text is decoded with the right code page instead of Latin-1.
  final raw = _readRawId3(file);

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

  title = _clean(raw.title) ?? title;
  artist = _clean(raw.artist) ?? artist;
  album = _clean(raw.album) ?? album;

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
  if (s == null) return null;
  final v = repairLegacyText(s).replaceAll('\u0000', '').trim();
  return v.isEmpty ? null : v;
}

class _RawId3 {
  String? title;
  String? artist;
  String? album;
}

/// Reads ID3v2 / ID3v1 text frames directly so legacy encodings (GBK, Big5,
/// UTF-8 in an ISO-8859-1 frame) can be detected and decoded.
_RawId3 _readRawId3(File file) {
  final tags = _RawId3();
  RandomAccessFile? raf;
  try {
    raf = file.openSync();
    final head = raf.readSync(10);
    if (head.length == 10 &&
        head[0] == 0x49 &&
        head[1] == 0x44 &&
        head[2] == 0x33) {
      final version = head[3];
      final flags = head[5];
      final size = ((head[6] & 0x7F) << 21) |
          ((head[7] & 0x7F) << 14) |
          ((head[8] & 0x7F) << 7) |
          (head[9] & 0x7F);
      // Guard against corrupt sizes; cover art can make tags large.
      final readSize = size.clamp(0, 8 * 1024 * 1024).toInt();
      final body = raf.readSync(readSize);
      _parseId3v2(body, version, flags, tags);
    }
  } catch (_) {
    // Ignore malformed tags.
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }

  if (tags.title == null || tags.artist == null || tags.album == null) {
    try {
      final v1 = file.openSync();
      try {
        final length = v1.lengthSync();
        if (length >= 128) {
          v1.setPositionSync(length - 128);
          final tail = v1.readSync(128);
          if (tail.length == 128 &&
              tail[0] == 0x54 &&
              tail[1] == 0x41 &&
              tail[2] == 0x47) {
            String field(int start, int end) {
              var e = start;
              while (e < end && tail[e] != 0) {
                e++;
              }
              while (e > start && tail[e - 1] == 0x20) {
                e--;
              }
              return decodeLegacyBytes(tail.sublist(start, e)).trim();
            }

            tags.title ??= _nonEmpty(field(3, 33));
            tags.artist ??= _nonEmpty(field(33, 63));
            tags.album ??= _nonEmpty(field(63, 93));
          }
        }
      } finally {
        v1.closeSync();
      }
    } catch (_) {
      // Ignore.
    }
  }
  return tags;
}

String? _nonEmpty(String s) => s.isEmpty ? null : s;

int _syncSafe(Uint8List b, int o) =>
    ((b[o] & 0x7F) << 21) |
    ((b[o + 1] & 0x7F) << 14) |
    ((b[o + 2] & 0x7F) << 7) |
    (b[o + 3] & 0x7F);

int _u32be(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

Uint8List _removeUnsync(Uint8List data) {
  final out = <int>[];
  for (var i = 0; i < data.length; i++) {
    out.add(data[i]);
    if (data[i] == 0xFF && i + 1 < data.length && data[i + 1] == 0x00) {
      i++;
    }
  }
  return Uint8List.fromList(out);
}

void _parseId3v2(Uint8List body, int version, int flags, _RawId3 tags) {
  if (version < 2 || version > 4) return;
  var data = body;
  if ((flags & 0x80) != 0) {
    data = _removeUnsync(data);
  }

  var offset = 0;
  if ((flags & 0x40) != 0 && version >= 3 && data.length >= 4) {
    if (version == 3) {
      offset = _u32be(data, 0) + 4;
    } else {
      offset = _syncSafe(data, 0);
    }
  }
  if (offset < 0 || offset >= data.length) return;

  final idLen = version == 2 ? 3 : 4;
  final headerLen = version == 2 ? 6 : 10;

  while (offset + headerLen <= data.length) {
    var validId = true;
    for (var i = 0; i < idLen; i++) {
      final c = data[offset + i];
      if (!((c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A))) {
        validId = false;
        break;
      }
    }
    if (!validId) break;
    final id = _ascii(data, offset, idLen);

    final int frameSize;
    if (version == 2) {
      frameSize = (data[offset + 3] << 16) |
          (data[offset + 4] << 8) |
          data[offset + 5];
    } else if (version == 3) {
      frameSize = _u32be(data, offset + 4);
    } else {
      frameSize = _syncSafe(data, offset + 4);
    }

    final frameFlags = version == 2 ? 0 : (data[offset + 8] << 8) | data[offset + 9];
    final payloadStart = offset + headerLen;
    final payloadEnd = payloadStart + frameSize;
    if (frameSize <= 0 || payloadEnd > data.length) break;

    var payload = data.sublist(payloadStart, payloadEnd);
    if (version == 4) {
      if ((frameFlags & 0x0002) != 0) {
        payload = _removeUnsync(payload);
      }
      if ((frameFlags & 0x0001) != 0 && payload.length >= 4) {
        payload = payload.sublist(4);
      }
    }

    final text = _decodeId3Text(payload);
    if (text != null && text.isNotEmpty) {
      switch (id) {
        case 'TIT2':
        case 'TT2':
          tags.title ??= text;
          break;
        case 'TPE1':
        case 'TP1':
          tags.artist ??= text;
          break;
        case 'TALB':
        case 'TAL':
          tags.album ??= text;
          break;
      }
    }
    offset = payloadEnd;
  }
}

String? _decodeId3Text(Uint8List payload) {
  if (payload.isEmpty) return null;
  final encoding = payload[0];
  final data = payload.sublist(1);
  if (data.isEmpty) return null;

  String text;
  switch (encoding) {
    case 0:
      final nul = data.indexOf(0);
      text = decodeLegacyBytes(nul >= 0 ? data.sublist(0, nul) : data);
      break;
    case 1:
      text = _decodeUtf16Tag(data, withBom: true);
      break;
    case 2:
      text = _decodeUtf16Tag(data, withBom: false, bigEndian: true);
      break;
    case 3:
      final nul = data.indexOf(0);
      text = utf8.decode(nul >= 0 ? data.sublist(0, nul) : data,
          allowMalformed: true);
      break;
    default:
      final nul = data.indexOf(0);
      text = decodeLegacyBytes(nul >= 0 ? data.sublist(0, nul) : data);
  }
  final cleaned = text.replaceAll('\u0000', '').trim();
  return cleaned.isEmpty ? null : cleaned;
}

String _decodeUtf16Tag(
  Uint8List data, {
  required bool withBom,
  bool bigEndian = false,
}) {
  var start = 0;
  var be = bigEndian;
  if (withBom && data.length >= 2) {
    if (data[0] == 0xFF && data[1] == 0xFE) {
      start = 2;
      be = false;
    } else if (data[0] == 0xFE && data[1] == 0xFF) {
      start = 2;
      be = true;
    }
  }
  final units = <int>[];
  for (var i = start; i + 1 < data.length; i += 2) {
    final u = be
        ? (data[i] << 8) | data[i + 1]
        : data[i] | (data[i + 1] << 8);
    if (u == 0) break;
    units.add(u);
  }
  return String.fromCharCodes(units);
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

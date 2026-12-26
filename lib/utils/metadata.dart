import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;

import '../models/track.dart';
import 'aiff.dart';
import 'gapless.dart';
import 'replaygain.dart';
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
  int? bitDepth;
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

  try {
    bitDepth = _probeBitDepth(file);
  } catch (_) {
    // Ignore.
  }

  final ext = p.extension(path).toLowerCase();

  // audio_metadata_reader only reports an MP3 duration when a TLEN/APE tag
  // carries one, and misses plain CBR/VBR files that have an ID3v2 tag.
  // Probe the MPEG frames directly so every track shows its length before it
  // is played. This also covers MPEG Layer I/II (`.mp1`/`.mp2`). Read encoder
  // delay/padding metadata for MP3 so playback can trim MP3 encoder delay and
  // trailing padding.
  GaplessInfo? gapless;
  if (ext == '.mp3' || ext == '.mp1' || ext == '.mp2') {
    Uint8List? mpegData;
    try {
      mpegData = file.readAsBytesSync();
      if (ext == '.mp3') gapless = parseMp3Gapless(mpegData);
    } catch (_) {
      // Ignore malformed streams/tags.
    }
    try {
      final mpeg = _probeMpegAudio(file, mpegData);
      if (mpeg != null) {
        duration = mpeg.duration;
        bitrate = mpeg.bitrate;
        sampleRate = mpeg.sampleRate;
        channels ??= mpeg.channels;
      }
    } catch (_) {
      // Ignore malformed streams.
    }
    if (ext == '.mp3' && gapless != null && duration != null) {
      final trimmed = gapless.contentDuration(duration);
      if (trimmed > Duration.zero) duration = trimmed;
    }
  }

  // AIFF/AIFC: read the COMM/SSND headers directly for stream properties.
  // audio_metadata_reader parses AIFF tags and duration, but not channels or
  // bit depth, and treats compressed AIFC samples as PCM for the bitrate.
  if (ext == '.aif' || ext == '.aiff' || ext == '.aifc') {
    try {
      final info = readAiffInfo(file);
      sampleRate = info.sampleRate;
      channels = info.channels;
      bitDepth = info.bitsPerSample;
      if (info.bitrateKbps > 0) bitrate = info.bitrateKbps;
      if (info.duration > Duration.zero) duration = info.duration;
    } catch (_) {
      // Malformed AIFF: keep whatever audio_metadata_reader found.
    }
  }

  final containerGain = _readContainerReplayGain(file);
  final replayGain = ReplayGainTags(
    trackGainDb: raw.trackGainDb ?? containerGain.trackGainDb,
    trackPeak: raw.trackPeak ?? containerGain.trackPeak,
    albumGainDb: raw.albumGainDb ?? containerGain.albumGainDb,
    albumPeak: raw.albumPeak ?? containerGain.albumPeak,
  );

  final meta = TrackMetadata(
    title: title,
    artist: artist,
    album: album,
    genre: genre,
    year: year,
    bitrate: bitrate,
    sampleRate: sampleRate,
    channels: channels,
    bitDepth: bitDepth,
    duration: duration,
    gapless: gapless,
    replayGainTrackDb: replayGain.trackGainDb,
    replayGainTrackPeak: replayGain.trackPeak,
    replayGainAlbumDb: replayGain.albumGainDb,
    replayGainAlbumPeak: replayGain.albumPeak,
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
  double? trackGainDb;
  double? trackPeak;
  double? albumGainDb;
  double? albumPeak;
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

    if (id == 'TXXX' || id == 'TXX') {
      final kv = _parseId3Txxx(payload);
      if (kv != null) _applyReplayGainText(kv.$1, kv.$2, tags);
      offset = payloadEnd;
      continue;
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

void _applyReplayGainText(String description, String value, _RawId3 tags) {
  switch (description.trim().toUpperCase()) {
    case 'REPLAYGAIN_TRACK_GAIN':
      tags.trackGainDb ??= parseReplayGainGain(value);
      break;
    case 'REPLAYGAIN_TRACK_PEAK':
      tags.trackPeak ??= parseReplayGainPeak(value);
      break;
    case 'REPLAYGAIN_ALBUM_GAIN':
      tags.albumGainDb ??= parseReplayGainGain(value);
      break;
    case 'REPLAYGAIN_ALBUM_PEAK':
      tags.albumPeak ??= parseReplayGainPeak(value);
      break;
  }
}

/// Splits a TXXX frame payload into (description, value), honouring the text
/// encoding byte of ID3v2.2/2.3/2.4.
(String, String)? _parseId3Txxx(Uint8List payload) {
  if (payload.length < 2) return null;
  final encoding = payload[0];
  final data = payload.sublist(1);
  final String description;
  final String value;
  switch (encoding) {
    case 1:
    case 2:
      final sep = _findUtf16Nul(data);
      if (sep < 0) return null;
      final descBytes = data.sublist(0, sep);
      final withBom = encoding == 1;
      final descBe = withBom && _hasUtf16BeBom(descBytes);
      description = _decodeUtf16Tag(
        descBytes,
        withBom: withBom,
        bigEndian: !withBom,
      );
      if (sep + 2 >= data.length) return null;
      value = _decodeUtf16Tag(
        data.sublist(sep + 2),
        withBom: withBom,
        bigEndian: !withBom,
        noBomBigEndian: withBom ? descBe : null,
      );
    default:
      final sep = data.indexOf(0);
      if (sep < 0 || sep + 1 >= data.length) return null;
      description = _decodeTxxxText(encoding, data.sublist(0, sep));
      value = _decodeTxxxText(encoding, data.sublist(sep + 1));
  }
  final d = description.replaceAll('\u0000', '').trim();
  final v = value.replaceAll('\u0000', '').trim();
  if (d.isEmpty || v.isEmpty) return null;
  return (d, v);
}

String _decodeTxxxText(int encoding, Uint8List bytes) {
  final nul = bytes.indexOf(0);
  final slice = nul >= 0 ? bytes.sublist(0, nul) : bytes;
  if (encoding == 3) return utf8.decode(slice, allowMalformed: true);
  return decodeLegacyBytes(slice);
}

int _findUtf16Nul(Uint8List data) {
  for (var i = 0; i + 1 < data.length; i += 2) {
    if (data[i] == 0 && data[i + 1] == 0) return i;
  }
  return -1;
}

bool _hasUtf16BeBom(Uint8List data) =>
    data.length >= 2 && data[0] == 0xFE && data[1] == 0xFF;

/// Parses ReplayGain TXXX frames from an ID3v2 tag body (excluding the header).
///
/// [version] is the ID3v2 major version (2, 3 or 4); [flags] the header flags.
ReplayGainTags parseReplayGainId3v2(
  Uint8List body,
  int version, {
  int flags = 0,
}) {
  final raw = _RawId3();
  _parseId3v2(body, version, flags, raw);
  return ReplayGainTags(
    trackGainDb: raw.trackGainDb,
    trackPeak: raw.trackPeak,
    albumGainDb: raw.albumGainDb,
    albumPeak: raw.albumPeak,
  );
}

/// Parses the ReplayGain fields from a Vorbis comment structure starting at
/// [offset] (vendor length, vendor string, comment count, `KEY=value` list).
///
/// Out-of-bounds lengths stop parsing safely. Returns empty tags when no
/// ReplayGain comments are present or the data is malformed.
ReplayGainTags parseReplayGainVorbisComments(Uint8List data, {int offset = 0}) {
  double? trackGainDb;
  double? trackPeak;
  double? albumGainDb;
  double? albumPeak;
  var o = offset;
  if (o < 0 || o + 4 > data.length) return const ReplayGainTags();
  final vendorLen = _u32le(data, o);
  o += 4;
  if (vendorLen < 0 || o + vendorLen > data.length) {
    return const ReplayGainTags();
  }
  o += vendorLen;
  if (o + 4 > data.length) return const ReplayGainTags();
  final count = _u32le(data, o);
  o += 4;

  var remaining = count;
  while (remaining > 0 && o + 4 <= data.length) {
    remaining--;
    final len = _u32le(data, o);
    o += 4;
    if (len < 0 || o + len > data.length) break;
    final raw = utf8.decode(data.sublist(o, o + len), allowMalformed: true);
    o += len;
    final eq = raw.indexOf('=');
    if (eq <= 0) continue;
    final key = raw.substring(0, eq).trim().toUpperCase();
    final value = raw.substring(eq + 1);
    switch (key) {
      case 'REPLAYGAIN_TRACK_GAIN':
        trackGainDb ??= parseReplayGainGain(value);
        break;
      case 'REPLAYGAIN_TRACK_PEAK':
        trackPeak ??= parseReplayGainPeak(value);
        break;
      case 'REPLAYGAIN_ALBUM_GAIN':
        albumGainDb ??= parseReplayGainGain(value);
        break;
      case 'REPLAYGAIN_ALBUM_PEAK':
        albumPeak ??= parseReplayGainPeak(value);
        break;
    }
  }
  if (trackGainDb == null &&
      trackPeak == null &&
      albumGainDb == null &&
      albumPeak == null) {
    return const ReplayGainTags();
  }
  return ReplayGainTags(
    trackGainDb: trackGainDb,
    trackPeak: trackPeak,
    albumGainDb: albumGainDb,
    albumPeak: albumPeak,
  );
}

/// Reads ReplayGain tags from FLAC VORBIS_COMMENT blocks or Ogg Vorbis/Opus
/// comment headers. Returns empty tags for other containers or on any error.
ReplayGainTags _readContainerReplayGain(File file) {
  RandomAccessFile? raf;
  try {
    raf = file.openSync();
    final head = raf.readSync(10);
    if (head.length < 4) return const ReplayGainTags();
    var skip = 0;
    if (head.length >= 10 &&
        head[0] == 0x49 &&
        head[1] == 0x44 &&
        head[2] == 0x33) {
      final size = _syncSafe(head, 6);
      skip = 10 + size + (((head[5] & 0x10) != 0) ? 10 : 0);
    }
    raf.setPositionSync(skip);
    final magic = raf.readSync(4);
    if (magic.length < 4) return const ReplayGainTags();
    final isFlac =
        magic[0] == 0x66 &&
        magic[1] == 0x4C &&
        magic[2] == 0x61 &&
        magic[3] == 0x43; // fLaC
    final isOgg =
        magic[0] == 0x4F &&
        magic[1] == 0x67 &&
        magic[2] == 0x67 &&
        magic[3] == 0x53; // OggS
    if (!isFlac && !isOgg) return const ReplayGainTags();
    raf.setPositionSync(skip);
    final data = raf.readSync(8 * 1024 * 1024);
    if (isFlac) return _parseFlacReplayGain(data, 4);
    return _parseOggReplayGain(data);
  } catch (_) {
    return const ReplayGainTags();
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

ReplayGainTags _parseFlacReplayGain(Uint8List data, int offset) {
  var o = offset;
  while (o + 4 <= data.length) {
    final b0 = data[o];
    final isLast = (b0 & 0x80) != 0;
    final type = b0 & 0x7F;
    final len = (data[o + 1] << 16) | (data[o + 2] << 8) | data[o + 3];
    final start = o + 4;
    final end = start + len;
    if (end > data.length) break;
    if (type == 4) {
      final tags = parseReplayGainVorbisComments(
        Uint8List.sublistView(data, start, end),
      );
      if (!tags.isEmpty) return tags;
    }
    if (isLast) break;
    o = end;
  }
  return const ReplayGainTags();
}

ReplayGainTags _parseOggReplayGain(Uint8List data) {
  var o = 0;
  final packet = <int>[];
  while (o + 27 <= data.length) {
    if (data[o] != 0x4F ||
        data[o + 1] != 0x67 ||
        data[o + 2] != 0x67 ||
        data[o + 3] != 0x53) {
      break;
    }
    final segmentCount = data[o + 26];
    final tableStart = o + 27;
    if (tableStart + segmentCount > data.length) break;
    var payloadSize = 0;
    for (var i = 0; i < segmentCount; i++) {
      payloadSize += data[tableStart + i];
    }
    var p = tableStart + segmentCount;
    if (p + payloadSize > data.length) break;
    for (var i = 0; i < segmentCount; i++) {
      final len = data[tableStart + i];
      for (var j = 0; j < len; j++) {
        packet.add(data[p + j]);
      }
      p += len;
      if (len < 255) {
        final tags = _parseOggCommentPacket(packet);
        if (tags != null) return tags;
        packet.clear();
      }
    }
    o = p;
  }
  return const ReplayGainTags();
}

ReplayGainTags? _parseOggCommentPacket(List<int> packet) {
  // Vorbis comment header starts with 0x03 "vorbis"; Opus with "OpusTags".
  var offset = -1;
  if (packet.length >= 7 &&
      packet[0] == 0x03 &&
      packet[1] == 0x76 &&
      packet[2] == 0x6F &&
      packet[3] == 0x72 &&
      packet[4] == 0x62 &&
      packet[5] == 0x69 &&
      packet[6] == 0x73) {
    offset = 7;
  } else if (packet.length >= 8 &&
      packet[0] == 0x4F &&
      packet[1] == 0x70 &&
      packet[2] == 0x75 &&
      packet[3] == 0x73 &&
      packet[4] == 0x54 &&
      packet[5] == 0x61 &&
      packet[6] == 0x67 &&
      packet[7] == 0x73) {
    offset = 8;
  }
  if (offset < 0) return null;
  return parseReplayGainVorbisComments(
    Uint8List.fromList(packet.sublist(offset)),
  );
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
  bool? noBomBigEndian,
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
    } else if (noBomBigEndian != null) {
      be = noBomBigEndian;
    }
  }
  if (start == 0 && noBomBigEndian != null) be = noBomBigEndian;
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

    // AIFF/AIFC is parsed by the dedicated header reader in _probeSync;
    // do not fall through to the MPEG scan below.
    if (_ascii(head, 0, 4) == 'FORM' &&
        (_ascii(head, 8, 4) == 'AIFF' || _ascii(head, 8, 4) == 'AIFC')) {
      return null;
    }

    // MPEG audio (MP1/MP2/MP3): skip an ID3v2 tag, then read the channel
    // mode of the first frame.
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
      final h = _parseMpegHeader(head, i);
      if (h != null) return h.channels;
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

/// Best-effort bit depth from a WAV PCM header or FLAC STREAMINFO block.
int? _probeBitDepth(File file) {
  RandomAccessFile? raf;
  try {
    raf = file.openSync();
    final head = raf.readSync(64 * 1024);
    if (head.length < 22) return null;

    // WAV / RIFF: `fmt ` chunk carries the format tag and bits per sample.
    if (_ascii(head, 0, 4) == 'RIFF' && _ascii(head, 8, 4) == 'WAVE') {
      var off = 12;
      while (off + 8 <= head.length) {
        final id = _ascii(head, off, 4);
        final size = _u32le(head, off + 4);
        if (id == 'fmt ') {
          if (off + 24 > head.length) return null;
          final format = _u16le(head, off + 8);
          final bits = _u16le(head, off + 22);
          if (format == 1 || format == 3) {
            return bits > 0 ? bits : null;
          }
          if (format == 0xFFFE && size >= 40 && off + 28 <= head.length) {
            final valid = _u16le(head, off + 26);
            if (valid > 0) return valid;
            return bits > 0 ? bits : null;
          }
          return null;
        }
        if (size < 0) break;
        off += 8 + size + (size.isOdd ? 1 : 0);
      }
      return null;
    }

    // FLAC STREAMINFO: bits per sample live in the low bit of byte 20 and
    // the high nibble of byte 21, stored as (bits - 1).
    if (_ascii(head, 0, 4) == 'fLaC') {
      if (head.length < 26) return null;
      if ((head[4] & 0x7F) != 0) return null; // STREAMINFO is block type 0.
      final bits = (((head[20] & 0x01) << 4) | ((head[21] >> 4) & 0x0F)) + 1;
      return bits;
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

// ---------------------------------------------------------------------------
// MPEG frame probe (duration / bitrate / sample rate / channels)
// ---------------------------------------------------------------------------

class _MpegInfo {
  const _MpegInfo({
    required this.duration,
    required this.bitrate,
    required this.sampleRate,
    required this.channels,
  });

  final Duration duration;
  final int bitrate; // kbps
  final int sampleRate;
  final int channels;
}

class _MpegHeader {
  const _MpegHeader({
    required this.version,
    required this.layer,
    required this.bitrate,
    required this.sampleRate,
    required this.channels,
    required this.frameLength,
    required this.samplesPerFrame,
  });

  final int version; // 1 = MPEG-1, 2 = MPEG-2, 25 = MPEG-2.5
  final int layer; // 1, 2 or 3
  final int bitrate; // bits per second
  final int sampleRate;
  final int channels;
  final int frameLength; // bytes
  final int samplesPerFrame;

  int get sideInfoSize {
    if (layer != 3) return 0;
    if (version == 1) return channels == 1 ? 17 : 32;
    return channels == 1 ? 9 : 17;
  }
}

const List<int> _mp3BitratesV1L1 = [
  0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448, 0,
];
const List<int> _mp3BitratesV1L2 = [
  0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384, 0,
];
const List<int> _mp3BitratesV1L3 = [
  0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0,
];
const List<int> _mp3BitratesV2L1 = [
  0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256, 0,
];
const List<int> _mp3BitratesV2L23 = [
  0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0,
];
const List<int> _mp3SampleRatesV1 = [44100, 48000, 32000];

_MpegHeader? _parseMpegHeader(Uint8List b, int o) {
  if (o < 0 || o + 4 > b.length) return null;
  final w = (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
  // 11-bit frame sync.
  if ((w & 0xFFE00000) != 0xFFE00000) return null;
  final verBits = (w >> 19) & 3;
  final layerBits = (w >> 17) & 3;
  final brIdx = (w >> 12) & 0xF;
  final srIdx = (w >> 10) & 3;
  final padding = (w >> 9) & 1;
  final mode = (w >> 6) & 3;
  if (verBits == 1 ||
      layerBits == 0 ||
      brIdx == 0 ||
      brIdx == 15 ||
      srIdx == 3) {
    return null;
  }
  final version = verBits == 3 ? 1 : (verBits == 2 ? 2 : 25);
  final layer = 4 - layerBits;

  final int kbps;
  if (version == 1) {
    kbps = (layer == 1
            ? _mp3BitratesV1L1
            : layer == 2
            ? _mp3BitratesV1L2
            : _mp3BitratesV1L3)[brIdx];
  } else {
    kbps = (layer == 1 ? _mp3BitratesV2L1 : _mp3BitratesV2L23)[brIdx];
  }
  if (kbps <= 0) return null;
  final bitrate = kbps * 1000;

  var sampleRate = _mp3SampleRatesV1[srIdx];
  if (version == 2) {
    sampleRate ~/= 2;
  } else if (version == 25) {
    sampleRate ~/= 4;
  }

  final int frameLength;
  if (layer == 1) {
    frameLength = ((12 * bitrate ~/ sampleRate) + padding) * 4;
  } else if (layer == 2) {
    frameLength = 144 * bitrate ~/ sampleRate + padding;
  } else {
    frameLength =
        (version == 1 ? 144 : 72) * bitrate ~/ sampleRate + padding;
  }
  if (frameLength < 24) return null;

  final int samplesPerFrame;
  if (layer == 1) {
    samplesPerFrame = 384;
  } else if (layer == 2) {
    samplesPerFrame = 1152;
  } else {
    samplesPerFrame = version == 1 ? 1152 : 576;
  }

  return _MpegHeader(
    version: version,
    layer: layer,
    bitrate: bitrate,
    sampleRate: sampleRate,
    channels: mode == 3 ? 1 : 2,
    frameLength: frameLength,
    samplesPerFrame: samplesPerFrame,
  );
}

bool _mpegCompatible(_MpegHeader a, _MpegHeader b) =>
    a.version == b.version && a.layer == b.layer && a.sampleRate == b.sampleRate;

/// Finds the next plausible MPEG frame at or after [from].
int? _findMpegFrame(
  Uint8List data,
  int from,
  int end, {
  _MpegHeader? like,
  int maxScan = 1 << 20,
}) {
  final limit = min(end, from + maxScan);
  for (var i = from; i + 4 <= limit; i++) {
    final h = _parseMpegHeader(data, i);
    if (h == null) continue;
    if (like != null && !_mpegCompatible(h, like)) continue;
    final next = i + h.frameLength;
    if (next + 4 <= end) {
      final h2 = _parseMpegHeader(data, next);
      if (h2 == null || !_mpegCompatible(h, h2)) continue;
    } else if (next > end + 2) {
      // Truncated frame that cannot be the last one.
      continue;
    }
    return i;
  }
  return null;
}

_MpegInfo? _probeMpegAudio(File file, [Uint8List? bytes]) {
  final data = bytes ?? file.readAsBytesSync();
  if (data.length < 4) return null;

  var start = 0;
  if (data.length >= 10 &&
      data[0] == 0x49 &&
      data[1] == 0x44 &&
      data[2] == 0x33) {
    final size = ((data[6] & 0x7F) << 21) |
        ((data[7] & 0x7F) << 14) |
        ((data[8] & 0x7F) << 7) |
        (data[9] & 0x7F);
    start = 10 + size + (((data[5] & 0x10) != 0) ? 10 : 0);
  }
  if (start >= data.length - 4) return null;

  var end = data.length;
  // A trailing ID3v1 tag is not audio.
  if (end >= 128 &&
      data[end - 128] == 0x54 &&
      data[end - 127] == 0x41 &&
      data[end - 126] == 0x47) {
    end -= 128;
  }

  final first = _findMpegFrame(data, start, end);
  if (first == null) return null;
  final firstHeader = _parseMpegHeader(data, first)!;

  // Xing / Info header in the first frame gives exact frame count (VBR).
  if (firstHeader.layer == 3) {
    final xing = first + 4 + firstHeader.sideInfoSize;
    if (xing + 12 <= end) {
      final tag = _ascii(data, xing, 4);
      if (tag == 'Xing' || tag == 'Info') {
        final flags = _u32be(data, xing + 4);
        var off = xing + 8;
        int? frames;
        int? bytes;
        if ((flags & 0x1) != 0 && off + 4 <= end) {
          frames = _u32be(data, off);
          off += 4;
        }
        if ((flags & 0x2) != 0 && off + 4 <= end) {
          bytes = _u32be(data, off);
        }
        if (frames != null && frames > 0) {
          final secs = frames * firstHeader.samplesPerFrame /
              firstHeader.sampleRate;
          if (secs > 0) {
            final kbps = (bytes != null && bytes > 0)
                ? (bytes * 8 / secs / 1000).round()
                : firstHeader.bitrate ~/ 1000;
            return _MpegInfo(
              duration: Duration(milliseconds: (secs * 1000).round()),
              bitrate: kbps,
              sampleRate: firstHeader.sampleRate,
              channels: firstHeader.channels,
            );
          }
        }
      }
    }
  }

  // No frame count available: walk every frame.
  var pos = first;
  var totalSamples = 0;
  var totalBytes = 0;
  while (pos + 4 <= end) {
    var h = _parseMpegHeader(data, pos);
    if (h == null || !_mpegCompatible(h, firstHeader)) {
      final next = _findMpegFrame(
        data,
        pos + 1,
        end,
        like: firstHeader,
        maxScan: 8192,
      );
      if (next == null) break;
      pos = next;
      h = _parseMpegHeader(data, pos);
      if (h == null) break;
    }
    totalSamples += h.samplesPerFrame;
    totalBytes += h.frameLength;
    pos += h.frameLength;
  }
  if (totalSamples <= 0) return null;
  final secs = totalSamples / firstHeader.sampleRate;
  final kbps = secs > 0 ? (totalBytes * 8 / secs / 1000).round() : 0;
  return _MpegInfo(
    duration: Duration(milliseconds: (secs * 1000).round()),
    bitrate: kbps > 0 ? kbps : firstHeader.bitrate ~/ 1000,
    sampleRate: firstHeader.sampleRate,
    channels: firstHeader.channels,
  );
}

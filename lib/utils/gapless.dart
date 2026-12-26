import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Encoder delay and trailing padding metadata for sample-accurate gapless
/// playback of compressed tracks.
///
/// Both values are in decoded samples at [sampleRate]. They come from a
/// LAME/Info/Xing header frame or an ID3v2 `iTunSMPB` tag on MP3 files.
///
/// flutter_soloud's MP3 decoder (dr_mp3) already parses a LAME tag and removes
/// its delay/padding from the decoded stream (including its 529-sample decoder
/// delay adjustment), so [decoderTrimmed] is set for those files and playback
/// must not trim them a second time. `iTunSMPB` is not read by dr_mp3, so those
/// files keep [decoderTrimmed] false and are trimmed here.
///
/// Ogg Vorbis and Ogg Opus files are intentionally not represented here:
/// flutter_soloud's bundled decoder (`mb_ogg.cpp`) already applies the Opus
/// pre-skip (`OpusHead`) and trims Vorbis/Opus streams to their granule
/// positions, so trimming them again would cut real audio.
class GaplessInfo {
  const GaplessInfo({
    required this.delaySamples,
    required this.paddingSamples,
    required this.sampleRate,
    this.decoderTrimmed = false,
  });

  /// Samples to discard at the start (encoder/decoder delay).
  final int delaySamples;

  /// Samples to discard at the end (encoder padding).
  final int paddingSamples;

  /// Decoded sample rate in Hz.
  final int sampleRate;

  /// True when the audio decoder already removes [delaySamples] and
  /// [paddingSamples] from its output (LAME/Xing headers decoded by dr_mp3).
  /// The values are still kept for metadata, duration estimation and display.
  final bool decoderTrimmed;

  /// Rejects negative or implausibly large trims (more than 10 seconds
  /// each), which usually indicate corrupt metadata.
  static const int maxTrimSeconds = 10;

  bool get isPlausible =>
      sampleRate > 0 &&
      delaySamples >= 0 &&
      paddingSamples >= 0 &&
      delaySamples <= sampleRate * maxTrimSeconds &&
      paddingSamples <= sampleRate * maxTrimSeconds;

  bool get hasTrims => delaySamples > 0 || paddingSamples > 0;

  Duration get delayDuration =>
      samplesToDuration(delaySamples, sampleRate);

  Duration get paddingDuration =>
      samplesToDuration(paddingSamples, sampleRate);

  /// Length of the audible content when the raw decoded stream lasts [raw].
  Duration contentDuration(Duration raw) => trimForLength(this, raw).content;

  static Duration samplesToDuration(int samples, int sampleRate) {
    if (samples <= 0 || sampleRate <= 0) return Duration.zero;
    return Duration(
      microseconds: (samples * Duration.microsecondsPerSecond / sampleRate)
          .round(),
    );
  }

  Map<String, dynamic> toJson() => {
        'delaySamples': delaySamples,
        'paddingSamples': paddingSamples,
        'sampleRate': sampleRate,
        if (decoderTrimmed) 'decoderTrimmed': true,
      };

  static GaplessInfo? fromJson(Object? json) {
    if (json is! Map) return null;
    final delay = json['delaySamples'];
    final padding = json['paddingSamples'];
    final sampleRate = json['sampleRate'];
    if (delay is! int || padding is! int || sampleRate is! int) return null;
    final info = GaplessInfo(
      delaySamples: delay,
      paddingSamples: padding,
      sampleRate: sampleRate,
      decoderTrimmed: json['decoderTrimmed'] == true,
    );
    return info.isPlausible ? info : null;
  }

  @override
  bool operator ==(Object other) =>
      other is GaplessInfo &&
      other.delaySamples == delaySamples &&
      other.paddingSamples == paddingSamples &&
      other.sampleRate == sampleRate &&
      other.decoderTrimmed == decoderTrimmed;

  @override
  int get hashCode =>
      Object.hash(delaySamples, paddingSamples, sampleRate, decoderTrimmed);

  @override
  String toString() =>
      'GaplessInfo(delay=$delaySamples, padding=$paddingSamples, '
      'rate=$sampleRate${decoderTrimmed ? ', decoderTrimmed' : ''})';
}

/// The trim boundaries derived from [GaplessInfo] for one decoded stream.
class GaplessTrim {
  const GaplessTrim({
    required this.trimStart,
    required this.trimEnd,
    required this.content,
  });

  const GaplessTrim.none(this.content)
      : trimStart = Duration.zero,
        trimEnd = Duration.zero;

  /// Raw-stream offset where audible content starts.
  final Duration trimStart;

  /// Trailing amount to cut from the raw stream.
  final Duration trimEnd;

  /// Audible content length (`raw - trimStart - trimEnd`).
  final Duration content;

  bool get hasTrims => trimStart > Duration.zero || trimEnd > Duration.zero;
}

/// Computes safe trims for a decoded stream of [rawLength].
///
/// Returns a no-trim result when [info] is missing, implausible, or would
/// trim away the whole stream.
GaplessTrim trimForLength(GaplessInfo? info, Duration rawLength) {
  if (rawLength <= Duration.zero) {
    return GaplessTrim.none(rawLength > Duration.zero ? rawLength : Duration.zero);
  }
  if (info == null || !info.isPlausible || !info.hasTrims) {
    return GaplessTrim.none(rawLength);
  }
  final start = info.delayDuration;
  final end = info.paddingDuration;
  if (start < Duration.zero ||
      end < Duration.zero ||
      start + end >= rawLength) {
    return GaplessTrim.none(rawLength);
  }
  return GaplessTrim(
    trimStart: start,
    trimEnd: end,
    content: rawLength - start - end,
  );
}

/// Trims to apply in Dart on top of the decoder's output for [rawLength].
///
/// [rawLength] is the stream length reported by the audio engine. When the
/// engine's decoder already removed the delay/padding
/// ([GaplessInfo.decoderTrimmed], e.g. LAME tags in dr_mp3) the engine length
/// is already the audible content and no further trim is applied. Otherwise
/// the computed delay/padding are applied (e.g. `iTunSMPB`-only MP3s).
GaplessTrim playbackTrimForLength(GaplessInfo? info, Duration rawLength) {
  if (info == null || info.decoderTrimmed) {
    return GaplessTrim.none(
      rawLength > Duration.zero ? rawLength : Duration.zero,
    );
  }
  return trimForLength(info, rawLength);
}

/// Offset subtracted from SoLoud's raw voice position to get the displayed
/// content position.
///
/// [scheduledWait] is the delay between calling `playScheduled` and the
/// scheduled start time: SoLoud advances a voice's stream position during that
/// wait even though no audio is emitted yet.
Duration playbackPositionOffset({
  required Duration trimStart,
  Duration scheduledWait = Duration.zero,
}) =>
    trimStart + scheduledWait;

/// Clamps a raw SoLoud voice position into the track's content window.
Duration positionFromRaw(
  Duration raw,
  Duration offset,
  Duration contentDuration,
) {
  final p = raw - offset;
  if (p <= Duration.zero) return Duration.zero;
  if (contentDuration > Duration.zero && p > contentDuration) {
    return contentDuration;
  }
  return p;
}

/// Absolute engine time at which [contentDuration] ends, given the current
/// engine clock and the content [elapsed] so far.
///
/// Returns `null` when the track has already ended or is closer than
/// [minLead] to its end, in which case scheduling the next voice is not safe
/// and the caller should use the event-driven fallback instead.
Duration? scheduledBoundary({
  required Duration engineNow,
  required Duration elapsed,
  required Duration contentDuration,
  Duration minLead = const Duration(milliseconds: 60),
}) {
  if (contentDuration <= Duration.zero) return null;
  final remaining = contentDuration - elapsed;
  if (remaining <= Duration.zero) return null;
  if (remaining < minLead) return null;
  return engineNow + remaining;
}

// ---------------------------------------------------------------------------
// MP3 gapless metadata parsing (LAME/Info/Xing and ID3v2 iTunSMPB)
// ---------------------------------------------------------------------------

/// Parses gapless delay/padding metadata from an MP3 file's bytes.
///
/// Prefers the LAME/Info/Xing header frame (the first MPEG Layer III frame)
/// and falls back to an ID3v2 `iTunSMPB` frame. Returns `null` when neither is
/// present or is malformed.
GaplessInfo? parseMp3Gapless(Uint8List data) {
  if (data.length < 4) return null;
  final audioStart = _id3v2Size(data);
  final frameStart = _findMp3FrameStart(data, audioStart);
  if (frameStart == null) return null;
  final header = _parseMp3FrameHeader(data, frameStart);
  if (header == null) return null;

  final xingOffset = frameStart + 4 + header.sideInfoSize;
  if (xingOffset + 8 <= data.length) {
    final tag = _ascii(data, xingOffset, 4);
    if (tag == 'Xing' || tag == 'Info') {
      final flags = _u32be(data, xingOffset + 4);
      var off = xingOffset + 8;
      if ((flags & 0x1) != 0) off += 4;
      if ((flags & 0x2) != 0) off += 4;
      if ((flags & 0x4) != 0) off += 100;
      if ((flags & 0x8) != 0) off += 4;
      final lame = _parseLameTag(data, off, header.sampleRate);
      if (lame != null) return lame;
    }
  }

  return parseId3v2ITunesGapless(data, sampleRate: header.sampleRate);
}

/// Parses an `iTunSMPB` value such as
/// ` 00000000 00000840 000001F4 0000000000001234 ...`.
///
/// Tokens are hex: header, encoder delay, padding, original sample count.
GaplessInfo? parseITunesSmpbText(String text, {required int sampleRate}) {
  if (sampleRate <= 0) return null;
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  final tokens = trimmed.split(RegExp(r'\s+'));
  if (tokens.length < 4) return null;
  int? hex(String s, {int maxDigits = 8}) {
    if (s.isEmpty || s.length > maxDigits) return null;
    if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(s)) return null;
    return int.tryParse(s, radix: 16);
  }

  final header = hex(tokens[0]);
  final delay = hex(tokens[1]);
  final padding = hex(tokens[2]);
  final original = hex(tokens[3], maxDigits: 16);
  if (header == null || delay == null || padding == null || original == null) {
    return null;
  }
  final info = GaplessInfo(
    delaySamples: delay,
    paddingSamples: padding,
    sampleRate: sampleRate,
  );
  return info.isPlausible ? info : null;
}

/// Scans an MP3's ID3v2 tag for a `TXXX` or `COMM` frame carrying
/// `iTunSMPB`, using [sampleRate] to interpret the sample counts.
GaplessInfo? parseId3v2ITunesGapless(
  Uint8List data, {
  required int sampleRate,
}) {
  if (sampleRate <= 0) return null;
  if (data.length < 10 ||
      data[0] != 0x49 ||
      data[1] != 0x44 ||
      data[2] != 0x33) {
    return null;
  }
  final version = data[3];
  if (version < 2 || version > 4) return null;
  final flags = data[5];
  final size = _syncSafe(data, 6);
  final tagEnd = math.min(data.length, 10 + size);
  if (tagEnd <= 10) return null;
  var body = Uint8List.sublistView(data, 10, tagEnd);
  if ((flags & 0x80) != 0) {
    body = _removeUnsync(body);
  }

  var off = 0;
  if ((flags & 0x40) != 0 && version >= 3 && body.length >= 4) {
    if (version == 3) {
      off = _u32be(body, 0) + 4;
    } else {
      off = _syncSafe(body, 0);
    }
  }
  if (off < 0 || off >= body.length) return null;

  final idLen = version == 2 ? 3 : 4;
  final headerLen = version == 2 ? 6 : 10;
  while (off + headerLen <= body.length) {
    final id = _ascii(body, off, idLen);
    if (!_validFrameId(body, off, idLen)) break;
    final int frameSize;
    if (version == 2) {
      frameSize = (body[off + 3] << 16) |
          (body[off + 4] << 8) |
          body[off + 5];
    } else if (version == 3) {
      frameSize = _u32be(body, off + 4);
    } else {
      frameSize = _syncSafe(body, off + 4);
    }
    final frameFlags =
        version == 2 ? 0 : (body[off + 8] << 8) | body[off + 9];
    final payloadStart = off + headerLen;
    final payloadEnd = payloadStart + frameSize;
    if (frameSize <= 0 || payloadEnd > body.length) break;
    var payload = Uint8List.sublistView(body, payloadStart, payloadEnd);
    off = payloadEnd;

    var skip = false;
    if (version == 4) {
      if ((frameFlags & 0x0002) != 0) payload = _removeUnsync(payload);
      if ((frameFlags & 0x0001) != 0 && payload.length >= 4) {
        payload = Uint8List.sublistView(payload, 4);
      }
      // Compression or encryption makes the payload unreadable here.
      if ((frameFlags & 0x000C) != 0) skip = true;
    } else if (version == 3) {
      if ((frameFlags & 0x00C0) != 0) skip = true;
    }
    if (skip) continue;

    if (id == 'TXXX' ||
        id == 'TXX' ||
        id == 'COMM' ||
        id == 'COM') {
      final isComment = id == 'COMM' || id == 'COM';
      final parsed = _readDescriptiveFrame(payload, isComment: isComment);
      if (parsed == null) continue;
      final desc = parsed.$1.trim().toLowerCase();
      final value = parsed.$2;
      final looksLike = desc == 'itunsmpb' ||
          desc == 'itun-smpb' ||
          _looksLikeITunesSmpb(value);
      if (!looksLike) continue;
      final info = parseITunesSmpbText(value, sampleRate: sampleRate);
      if (info != null) return info;
    }
  }
  return null;
}

bool _looksLikeITunesSmpb(String value) {
  final tokens = value.trim().split(RegExp(r'\s+'));
  if (tokens.length < 4) return false;
  if (!RegExp(r'^0+$').hasMatch(tokens[0])) return false;
  return RegExp(r'^[0-9a-fA-F]+$').hasMatch(tokens[1]) &&
      RegExp(r'^[0-9a-fA-F]+$').hasMatch(tokens[2]);
}

(String, String)? _readDescriptiveFrame(
  Uint8List payload, {
  required bool isComment,
}) {
  if (payload.isEmpty) return null;
  final encoding = payload[0];
  var start = isComment ? 4 : 1;
  if (start > payload.length) return null;
  final desc = _readNullTerminated(payload, start, encoding);
  if (desc == null) return null;
  final value = _decodeId3Text(
    payload,
    desc.next,
    payload.length,
    encoding,
  );
  return (desc.text, value);
}

({String text, int next})? _readNullTerminated(
  Uint8List data,
  int start,
  int encoding,
) {
  final wide = encoding == 1 || encoding == 2;
  if (wide) {
    var i = start;
    while (i + 1 < data.length) {
      if (data[i] == 0 && data[i + 1] == 0) {
        return (
          text: _decodeUtf16(data, start, i, bigEndian: encoding == 2),
          next: i + 2,
        );
      }
      i += 2;
    }
    return (
      text: _decodeUtf16(data, start, data.length, bigEndian: encoding == 2),
      next: data.length,
    );
  }
  var i = start;
  while (i < data.length && data[i] != 0) {
    i++;
  }
  final tag = _ascii(data, start, i - start);
  return (text: tag, next: i < data.length ? i + 1 : data.length);
}

String _decodeId3Text(
  Uint8List data,
  int start,
  int end,
  int encoding,
) {
  if (start >= end) return '';
  final b = Uint8List.sublistView(data, start, end);
  switch (encoding) {
    case 1:
      if (b.length >= 2 &&
          ((b[0] == 0xFF && b[1] == 0xFE) ||
              (b[0] == 0xFE && b[1] == 0xFF))) {
        final be = b[0] == 0xFE && b[1] == 0xFF;
        return _decodeUtf16(data, start + 2, end, bigEndian: be);
      }
      return _decodeUtf16(data, start, end, bigEndian: false);
    case 2:
      return _decodeUtf16(data, start, end, bigEndian: true);
    case 3:
      return utf8.decode(b, allowMalformed: true).replaceAll('\u0000', '');
    default:
      return latin1.decode(b).replaceAll('\u0000', '');
  }
}

String _decodeUtf16(
  Uint8List data,
  int start,
  int end, {
  required bool bigEndian,
}) {
  final units = <int>[];
  for (var i = start; i + 1 < end; i += 2) {
    final u = bigEndian
        ? (data[i] << 8) | data[i + 1]
        : data[i] | (data[i + 1] << 8);
    if (u == 0) break;
    units.add(u);
  }
  return String.fromCharCodes(units);
}

GaplessInfo? _parseLameTag(Uint8List data, int off, int sampleRate) {
  if (off < 0 || off + 24 > data.length) return null;
  // A LAME tag starts with a 9-byte encoder version string ("LAME3.100",
  // "Lavf58.76", ...). Require printable ASCII beginning with a letter so
  // random audio bytes after a bare Xing header are not misread.
  final first = data[off];
  final letter =
      (first >= 0x41 && first <= 0x5A) || (first >= 0x61 && first <= 0x7A);
  if (!letter) return null;
  for (var i = 0; i < 9; i++) {
    final b = data[off + i];
    if (b == 0) continue;
    if (b < 0x20 || b > 0x7E) return null;
  }
  // Bytes 21..23 hold 12-bit delay followed by 12-bit padding (the same
  // offsets dr_mp3 reads).
  final delay = (data[off + 21] << 4) | (data[off + 22] >> 4);
  final padding = ((data[off + 22] & 0x0F) << 8) | data[off + 23];
  final info = GaplessInfo(
    delaySamples: delay,
    paddingSamples: padding,
    sampleRate: sampleRate,
    // dr_mp3 in flutter_soloud parses the LAME tag and removes delay/padding
    // from the decoded stream itself, so playback must not trim again.
    decoderTrimmed: true,
  );
  return info.isPlausible ? info : null;
}

// --- Small byte helpers -----------------------------------------------------

int _syncSafe(Uint8List b, int o) =>
    ((b[o] & 0x7F) << 21) |
    ((b[o + 1] & 0x7F) << 14) |
    ((b[o + 2] & 0x7F) << 7) |
    (b[o + 3] & 0x7F);

int _u32be(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

String _ascii(Uint8List b, int off, int len) {
  if (off < 0 || len <= 0 || off + len > b.length) return '';
  return String.fromCharCodes(Uint8List.sublistView(b, off, off + len));
}

bool _validFrameId(Uint8List b, int off, int len) {
  for (var i = 0; i < len; i++) {
    final c = b[off + i];
    if (!((c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A))) {
      return false;
    }
  }
  return true;
}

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

int _id3v2Size(Uint8List data) {
  if (data.length >= 10 &&
      data[0] == 0x49 &&
      data[1] == 0x44 &&
      data[2] == 0x33) {
    final flags = data[5];
    final size = _syncSafe(data, 6);
    final footer = (flags & 0x10) != 0 ? 10 : 0;
    return math.min(data.length, 10 + size + footer);
  }
  return 0;
}

const List<int> _mp3BitratesV1L3 = [
  0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0,
];
const List<int> _mp3BitratesV2L3 = [
  0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0,
];
const List<int> _mp3SampleRates = [44100, 48000, 32000];

class _Mp3Layer3Header {
  const _Mp3Layer3Header({
    required this.sampleRate,
    required this.sideInfoSize,
  });

  final int sampleRate;
  final int sideInfoSize;
}

_Mp3Layer3Header? _parseMp3FrameHeader(Uint8List d, int o) {
  if (o < 0 || o + 4 > d.length) return null;
  final b0 = d[o];
  final b1 = d[o + 1];
  final b2 = d[o + 2];
  final b3 = d[o + 3];
  if (b0 != 0xFF || (b1 & 0xE0) != 0xE0) return null;
  final verBits = (b1 >> 3) & 3;
  if (verBits == 1) return null;
  final layerBits = (b1 >> 1) & 3;
  if (layerBits != 1) return null; // Layer III only
  final brIdx = (b2 >> 4) & 0xF;
  if (brIdx == 0 || brIdx == 15) return null;
  final srIdx = (b2 >> 2) & 3;
  if (srIdx == 3) return null;
  final padding = (b2 >> 1) & 1;
  final mode = (b3 >> 6) & 3;

  final version = verBits == 3 ? 1 : (verBits == 2 ? 2 : 25);
  final kbps = version == 1
      ? _mp3BitratesV1L3[brIdx]
      : _mp3BitratesV2L3[brIdx];
  if (kbps <= 0) return null;
  var sampleRate = _mp3SampleRates[srIdx];
  if (version == 2) {
    sampleRate ~/= 2;
  } else if (version == 25) {
    sampleRate ~/= 4;
  }
  final frameLength =
      (version == 1 ? 144 : 72) * kbps * 1000 ~/ sampleRate + padding;
  if (frameLength < 24) return null;
  final channels = mode == 3 ? 1 : 2;
  final sideInfo =
      version == 1 ? (channels == 1 ? 17 : 32) : (channels == 1 ? 9 : 17);
  return _Mp3Layer3Header(
    sampleRate: sampleRate,
    sideInfoSize: sideInfo,
  );
}

int? _findMp3FrameStart(Uint8List data, int from) {
  final limit = math.min(data.length - 4, from + 64 * 1024);
  for (var i = from; i <= limit; i++) {
    if (data[i] != 0xFF) continue;
    if (_parseMp3FrameHeader(data, i) != null) return i;
  }
  return null;
}

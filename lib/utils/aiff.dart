import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

/// Thrown when an AIFF/AIFC file is malformed or cannot be decoded.
class AiffFormatException implements Exception {
  const AiffFormatException(this.message);

  final String message;

  @override
  String toString() => 'AiffFormatException: $message';
}

/// Thrown when a valid AIFF/AIFC file uses a compression type the pure-Dart
/// decoder does not implement (for example IMA ADPCM `ima4`).
///
/// Callers can fall back to a platform decoder that may support it.
class AiffUnsupportedException extends AiffFormatException {
  const AiffUnsupportedException(
    super.message, {
    required this.compressionType,
  });

  final String compressionType;
}

/// How the samples in an AIFF/AIFC `SSND` chunk are encoded.
enum AiffSampleEncoding {
  pcmBigEndian,
  pcmLittleEndian,
  floatBigEndian,
  ulaw,
  alaw,
}

/// Stream properties parsed from an AIFF/AIFC `COMM` and `SSND` chunk.
class AiffInfo {
  const AiffInfo({
    required this.isAifc,
    required this.compressionType,
    required this.encoding,
    required this.channels,
    required this.numFrames,
    required this.bitsPerSample,
    required this.sampleRate,
    required this.dataOffset,
    required this.dataLength,
  });

  /// Whether the file is an AIFC (`FORM` type `AIFC`) container.
  final bool isAifc;

  /// Four-character compression type (`NONE` for plain AIFF).
  final String compressionType;

  final AiffSampleEncoding encoding;
  final int channels;

  /// Sample frames declared by the `COMM` chunk.
  final int numFrames;

  /// Sample size in bits (32/64 for float, 8 for ulaw/alaw).
  final int bitsPerSample;

  final int sampleRate;

  /// Absolute offset of the first audio byte in the file.
  final int dataOffset;

  /// Number of audio bytes available in the `SSND` chunk.
  final int dataLength;

  int get bytesPerSample => switch (encoding) {
    AiffSampleEncoding.pcmBigEndian ||
    AiffSampleEncoding.pcmLittleEndian => (bitsPerSample + 7) ~/ 8,
    AiffSampleEncoding.floatBigEndian => bitsPerSample == 64 ? 8 : 4,
    AiffSampleEncoding.ulaw || AiffSampleEncoding.alaw => 1,
  };

  int get frameSize => channels * bytesPerSample;

  int get availableFrames => dataLength ~/ frameSize;

  /// Number of frames that can actually be decoded.
  ///
  /// Uses the declared frame count when present, clamped to the bytes
  /// available in the `SSND` chunk. Files that declare zero frames but carry
  /// audio data decode the available frames instead.
  int get frameCount {
    final available = availableFrames;
    if (numFrames <= 0) return available;
    return math.min(numFrames, available);
  }

  Duration get duration {
    final frames = frameCount;
    if (frames <= 0 || sampleRate <= 0) return Duration.zero;
    return Duration(microseconds: (frames * 1000000 / sampleRate).round());
  }

  /// Approximate bitrate in kbps from the sample format (uncompressed) or the
  /// stored sample size (compressed AIFC).
  int get bitrateKbps {
    if (sampleRate <= 0 || channels <= 0 || bytesPerSample <= 0) return 0;
    return (sampleRate * channels * bytesPerSample * 8 / 1000).round();
  }
}

/// Parses the AIFF/AIFC header in [bytes].
///
/// Throws [AiffFormatException] with a descriptive message when the file is
/// malformed, and [AiffUnsupportedException] for unsupported AIFC compression
/// types.
AiffInfo parseAiffInfo(Uint8List bytes) => _parseAiff(_BytesSource(bytes));

/// Reads only the headers of an AIFF/AIFC [file] without loading the audio
/// data. Useful for metadata probing.
AiffInfo readAiffInfo(File file) {
  final raf = file.openSync();
  try {
    return _parseAiff(_FileSource(raf));
  } finally {
    raf.closeSync();
  }
}

/// Decodes an AIFF/AIFC file to a 16-bit little-endian PCM WAV byte stream.
///
/// Supports big-endian PCM (8/16/24/32-bit), AIFC `sowt` little-endian PCM,
/// `fl32`/`fl64` float, and G.711 `ulaw`/`alaw`. Output is always 16-bit PCM
/// so every SoLoud build can play it.
Uint8List decodeAiffToWav(Uint8List bytes) {
  final info = parseAiffInfo(bytes);
  final frames = info.frameCount;
  if (frames <= 0) {
    throw const AiffFormatException('AIFF file contains no audio frames');
  }
  final sampleCount = frames * info.channels;
  final dataBytes = sampleCount * info.bytesPerSample;
  final dataStart = info.dataOffset;
  if (dataStart < 0 || dataStart + dataBytes > bytes.length) {
    throw const AiffFormatException('Truncated SSND audio data');
  }
  final data = Uint8List.sublistView(bytes, dataStart, dataStart + dataBytes);
  final outBytes = sampleCount * 2;
  if (outBytes > 0xFFFFFFFF - 36) {
    throw const AiffFormatException('Audio is too large to convert to WAV');
  }
  final out = Uint8List(44 + outBytes);
  out.setRange(0, 44, _wavHeader(outBytes, info.channels, info.sampleRate));
  final outData = ByteData.sublistView(out, 44);
  switch (info.encoding) {
    case AiffSampleEncoding.pcmBigEndian:
    case AiffSampleEncoding.pcmLittleEndian:
      _decodePcm(data, outData, info, sampleCount);
    case AiffSampleEncoding.floatBigEndian:
      _decodeFloat(data, outData, info, sampleCount);
    case AiffSampleEncoding.ulaw:
      for (var i = 0; i < sampleCount; i++) {
        outData.setInt16(i * 2, _ulawToLinear(data[i]), Endian.little);
      }
    case AiffSampleEncoding.alaw:
      for (var i = 0; i < sampleCount; i++) {
        outData.setInt16(i * 2, _alawToLinear(data[i]), Endian.little);
      }
  }
  return out;
}

/// Decodes an AIFF/AIFC file at [path] to WAV on a background isolate.
Future<Uint8List> decodeAiffFileToWav(String path) {
  return Isolate.run(() => decodeAiffToWav(File(path).readAsBytesSync()));
}

// ---------------------------------------------------------------------------
// Chunk parsing
// ---------------------------------------------------------------------------

abstract class _Source {
  int get length;
  Uint8List read(int offset, int length);
}

class _BytesSource implements _Source {
  _BytesSource(this.bytes);

  final Uint8List bytes;

  @override
  int get length => bytes.length;

  @override
  Uint8List read(int offset, int length) {
    if (offset < 0 || length < 0 || offset + length > bytes.length) {
      throw const AiffFormatException('Unexpected end of file');
    }
    return Uint8List.sublistView(bytes, offset, offset + length);
  }
}

class _FileSource implements _Source {
  _FileSource(this.raf) : length = raf.lengthSync();

  final RandomAccessFile raf;

  @override
  final int length;

  @override
  Uint8List read(int offset, int length) {
    if (offset < 0 || length < 0 || offset + length > this.length) {
      throw const AiffFormatException('Unexpected end of file');
    }
    raf.setPositionSync(offset);
    final data = raf.readSync(length);
    if (data.length != length) {
      throw const AiffFormatException('Unexpected end of file');
    }
    return data;
  }
}

AiffInfo _parseAiff(_Source source) {
  if (source.length < 12) {
    throw const AiffFormatException(
      'File is too small to be an AIFF/AIFC file',
    );
  }
  final head = source.read(0, 12);
  if (_ascii(head, 0, 4) != 'FORM') {
    throw const AiffFormatException('Not an AIFF file: missing FORM header');
  }
  final formSize = _u32be(head, 4);
  final formType = _ascii(head, 8, 4);
  if (formType != 'AIFF' && formType != 'AIFC') {
    throw AiffFormatException(
      'Unsupported IFF form type "$formType" (expected AIFF or AIFC)',
    );
  }
  final isAifc = formType == 'AIFC';

  // Prefer the FORM size when it is plausible; otherwise fall back to the
  // file length so files with a bad FORM size still get useful errors.
  var end = source.length;
  if (formSize >= 4) {
    final declaredEnd = 8 + formSize;
    if (declaredEnd >= 12 && declaredEnd <= source.length) end = declaredEnd;
  }

  int? channels;
  int? numFrames;
  int? rawBits;
  int? sampleRate;
  String? compressionType;
  int? ssndDataStart;
  int? ssndSize;

  var offset = 12;
  while (offset + 8 <= end) {
    final header = source.read(offset, 8);
    final id = _ascii(header, 0, 4);
    final size = _u32be(header, 4);
    final dataStart = offset + 8;
    final dataEnd = dataStart + size;
    if (dataEnd > end) {
      if (id == 'COMM' || id == 'SSND') {
        throw AiffFormatException(
          'Truncated "$id" chunk (declared $size bytes, '
          '${end - dataStart} available)',
        );
      }
      break;
    }
    if (id == 'COMM' && channels == null) {
      final need = isAifc ? 22 : 18;
      if (size < need) {
        throw AiffFormatException(
          'Invalid COMM chunk: expected at least $need bytes, got $size',
        );
      }
      final data = source.read(dataStart, need);
      channels = _u16be(data, 0);
      numFrames = _u32be(data, 2);
      rawBits = _u16be(data, 6);
      final rate = _decodeExtended80(data, 8);
      if (rate == null || !rate.isFinite || rate <= 0 || rate > 1000000) {
        throw AiffFormatException(
          'Invalid COMM chunk: invalid sample rate $rate',
        );
      }
      sampleRate = rate.round();
      compressionType = isAifc ? _ascii(data, 18, 4) : 'NONE';
    } else if (id == 'SSND' && ssndDataStart == null) {
      if (size < 8) {
        throw AiffFormatException(
          'Invalid SSND chunk: expected at least 8 bytes, got $size',
        );
      }
      final data = source.read(dataStart, 8);
      final soundOffset = _u32be(data, 0);
      if (soundOffset > size - 8) {
        throw AiffFormatException(
          'Invalid SSND chunk: data offset $soundOffset exceeds '
          '${size - 8} data bytes',
        );
      }
      ssndDataStart = dataStart + 8 + soundOffset;
      ssndSize = size - 8 - soundOffset;
    }
    final next = dataEnd + (size.isOdd ? 1 : 0);
    if (next <= offset) break;
    offset = next;
  }

  if (channels == null ||
      numFrames == null ||
      rawBits == null ||
      sampleRate == null ||
      compressionType == null) {
    throw const AiffFormatException('Missing COMM chunk');
  }
  if (ssndDataStart == null || ssndSize == null) {
    throw const AiffFormatException('Missing SSND chunk');
  }
  if (channels <= 0 || channels > 64) {
    throw AiffFormatException(
      'Invalid COMM chunk: unsupported channel count $channels',
    );
  }

  final comp = compressionType;
  final AiffSampleEncoding encoding;
  var bits = rawBits;
  switch (comp) {
    case 'NONE':
    case 'twos':
    case 'in24':
    case 'in32':
      encoding = AiffSampleEncoding.pcmBigEndian;
      if (bits <= 0 || bits > 32) {
        throw AiffFormatException(
          'Invalid COMM chunk: unsupported sample size $bits bits',
        );
      }
    case 'sowt':
    case '23ni':
    case '32ni':
      encoding = AiffSampleEncoding.pcmLittleEndian;
      if (bits <= 0 || bits > 32) {
        throw AiffFormatException(
          'Invalid COMM chunk: unsupported sample size $bits bits',
        );
      }
    case 'fl32':
    case 'FL32':
      encoding = AiffSampleEncoding.floatBigEndian;
      bits = 32;
    case 'fl64':
    case 'FL64':
      encoding = AiffSampleEncoding.floatBigEndian;
      bits = 64;
    case 'ulaw':
    case 'ULAW':
      encoding = AiffSampleEncoding.ulaw;
      bits = 8;
    case 'alaw':
    case 'ALAW':
      encoding = AiffSampleEncoding.alaw;
      bits = 8;
    default:
      throw AiffUnsupportedException(
        'Unsupported AIFC compression type "$comp"',
        compressionType: comp,
      );
  }

  return AiffInfo(
    isAifc: isAifc,
    compressionType: comp,
    encoding: encoding,
    channels: channels,
    numFrames: numFrames,
    bitsPerSample: bits,
    sampleRate: sampleRate,
    dataOffset: ssndDataStart,
    dataLength: ssndSize,
  );
}

double? _decodeExtended80(Uint8List b, int o) {
  final exponent = ((b[o] & 0x7F) << 8) | b[o + 1];
  final negative = (b[o] & 0x80) != 0;
  var mantissa = 0.0;
  for (var i = 2; i < 10; i++) {
    mantissa = mantissa * 256 + b[o + i];
  }
  if (mantissa == 0) return 0;
  if (exponent == 0x7FFF) return double.nan;
  final value = mantissa * math.pow(2.0, exponent - 16383 - 63);
  return negative ? -value : value;
}

String _ascii(Uint8List b, int offset, int length) =>
    String.fromCharCodes(b, offset, offset + length);

int _u16be(Uint8List b, int o) => (b[o] << 8) | b[o + 1];

int _u32be(Uint8List b, int o) =>
    (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

// ---------------------------------------------------------------------------
// Sample conversion
// ---------------------------------------------------------------------------

void _decodePcm(Uint8List data, ByteData out, AiffInfo info, int sampleCount) {
  final bytesPerSample = info.bytesPerSample;
  final containerBits = bytesPerSample * 8;
  final signBit = 1 << (containerBits - 1);
  final modulus = 1 << containerBits;
  final shift = containerBits - 16;
  final bigEndian = info.encoding == AiffSampleEncoding.pcmBigEndian;
  var inPos = 0;
  for (var i = 0; i < sampleCount; i++) {
    var raw = 0;
    if (bigEndian) {
      for (var j = 0; j < bytesPerSample; j++) {
        raw = (raw << 8) | data[inPos + j];
      }
    } else {
      for (var j = bytesPerSample - 1; j >= 0; j--) {
        raw = (raw << 8) | data[inPos + j];
      }
    }
    inPos += bytesPerSample;
    var value = (raw & signBit) != 0 ? raw - modulus : raw;
    if (shift > 0) {
      value >>= shift;
    } else if (shift < 0) {
      value <<= -shift;
    }
    if (value > 32767) value = 32767;
    if (value < -32768) value = -32768;
    out.setInt16(i * 2, value, Endian.little);
  }
}

void _decodeFloat(
  Uint8List data,
  ByteData out,
  AiffInfo info,
  int sampleCount,
) {
  final view = ByteData.sublistView(data);
  final is64 = info.bytesPerSample == 8;
  final stride = is64 ? 8 : 4;
  var pos = 0;
  for (var i = 0; i < sampleCount; i++) {
    final v = is64
        ? view.getFloat64(pos, Endian.big)
        : view.getFloat32(pos, Endian.big);
    pos += stride;
    out.setInt16(i * 2, _floatToInt16(v), Endian.little);
  }
}

int _floatToInt16(double v) {
  if (v.isNaN) return 0;
  final scaled = v * 32768.0;
  if (scaled >= 32767.0) return 32767;
  if (scaled <= -32768.0) return -32768;
  return scaled.round();
}

int _ulawToLinear(int byte) {
  var u = (~byte) & 0xFF;
  final sign = u & 0x80;
  final exponent = (u >> 4) & 0x07;
  final mantissa = u & 0x0F;
  var sample = ((mantissa << 3) + 0x84) << exponent;
  sample -= 0x84;
  return sign != 0 ? -sample : sample;
}

int _alawToLinear(int byte) {
  final a = byte ^ 0x55;
  final sign = a & 0x80;
  final exponent = (a >> 4) & 0x07;
  final mantissa = a & 0x0F;
  final sample = exponent == 0
      ? (mantissa << 4) + 8
      : ((mantissa << 4) + 0x108) << (exponent - 1);
  return sign != 0 ? sample : -sample;
}

Uint8List _wavHeader(int dataBytes, int channels, int sampleRate) {
  final b = ByteData(44);
  void writeAscii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      b.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  b.setUint32(4, 36 + dataBytes, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, channels, Endian.little);
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, sampleRate * channels * 2, Endian.little);
  b.setUint16(32, channels * 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  b.setUint32(40, dataBytes, Endian.little);
  return b.buffer.asUint8List();
}

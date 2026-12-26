import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:amplayer/utils/aiff.dart';
import 'package:amplayer/utils/metadata.dart';

List<int> _u16be(int v) => [(v >> 8) & 0xFF, v & 0xFF];

List<int> _u32be(int v) => [
  (v >> 24) & 0xFF,
  (v >> 16) & 0xFF,
  (v >> 8) & 0xFF,
  v & 0xFF,
];

/// Encodes a positive integer sample rate as an 80-bit extended float.
Uint8List _extended80(int rate) {
  final out = Uint8List(10);
  if (rate <= 0) return out;
  final big = BigInt.from(rate);
  final msb = big.bitLength - 1;
  final exponent = 16383 + msb;
  out[0] = (exponent >> 8) & 0x7F;
  out[1] = exponent & 0xFF;
  final mantissa = big << (63 - msb);
  for (var i = 0; i < 8; i++) {
    out[2 + i] = ((mantissa >> (8 * (7 - i))) & BigInt.from(0xFF)).toInt();
  }
  return out;
}

List<int> _chunk(String id, List<int> data) => [
  ...id.codeUnits,
  ..._u32be(data.length),
  ...data,
  if (data.length.isOdd) 0,
];

Uint8List _buildAiff({
  String formType = 'AIFF',
  String compressionType = 'NONE',
  int channels = 2,
  int sampleRate = 44100,
  int bits = 16,
  int? numFrames,
  required List<int> audioData,
  List<List<int>> chunksBefore = const [],
  List<List<int>> chunksBetween = const [],
  List<List<int>> chunksAfter = const [],
  int ssndOffset = 0,
  bool includeComm = true,
  bool includeSsnd = true,
  int? formSizeOverride,
}) {
  final bytesPerSample = (bits + 7) ~/ 8;
  final frames =
      numFrames ??
      (channels > 0 && bytesPerSample > 0
          ? audioData.length ~/ (channels * bytesPerSample)
          : 0);
  final comm = <int>[
    ..._u16be(channels),
    ..._u32be(frames),
    ..._u16be(bits),
    ..._extended80(sampleRate),
    if (formType == 'AIFC') ...[...compressionType.codeUnits, 0],
  ];
  final ssnd = <int>[
    ..._u32be(ssndOffset),
    0,
    0,
    0,
    0,
    ...List.filled(ssndOffset, 0),
    ...audioData,
  ];
  final body = <int>[
    ...formType.codeUnits,
    for (final c in chunksBefore) ...c,
    if (includeComm) ..._chunk('COMM', comm),
    for (final c in chunksBetween) ...c,
    if (includeSsnd) ..._chunk('SSND', ssnd),
    for (final c in chunksAfter) ...c,
  ];
  return Uint8List.fromList([
    ...'FORM'.codeUnits,
    ..._u32be(formSizeOverride ?? body.length),
    ...body,
  ]);
}

List<int> _wavSamples(Uint8List wav) {
  final bd = ByteData.sublistView(wav);
  final dataBytes = bd.getUint32(40, Endian.little);
  expect(dataBytes, wav.length - 44);
  final samples = <int>[];
  for (var i = 44; i < wav.length; i += 2) {
    samples.add(bd.getInt16(i, Endian.little));
  }
  return samples;
}

void _expectWavHeader(
  Uint8List wav, {
  required int channels,
  required int sampleRate,
  required int frames,
}) {
  expect(String.fromCharCodes(wav, 0, 4), 'RIFF');
  expect(String.fromCharCodes(wav, 8, 12), 'WAVE');
  expect(String.fromCharCodes(wav, 12, 16), 'fmt ');
  expect(String.fromCharCodes(wav, 36, 40), 'data');
  final bd = ByteData.sublistView(wav);
  expect(bd.getUint32(4, Endian.little), wav.length - 8);
  expect(bd.getUint16(20, Endian.little), 1); // PCM
  expect(bd.getUint16(22, Endian.little), channels);
  expect(bd.getUint32(24, Endian.little), sampleRate);
  expect(bd.getUint32(28, Endian.little), sampleRate * channels * 2);
  expect(bd.getUint16(32, Endian.little), channels * 2);
  expect(bd.getUint16(34, Endian.little), 16);
  expect(bd.getUint32(40, Endian.little), frames * channels * 2);
  expect(wav.length, 44 + frames * channels * 2);
}

int _findChunk(Uint8List bytes, String id) {
  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final chunkId = String.fromCharCodes(bytes, offset, offset + 4);
    final size = ByteData.sublistView(bytes).getUint32(offset + 4, Endian.big);
    if (chunkId == id) return offset;
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  throw StateError('Chunk $id not found');
}

void _setU32be(Uint8List bytes, int offset, int value) {
  ByteData.sublistView(bytes).setUint32(offset, value, Endian.big);
}

void main() {
  group('parseAiffInfo', () {
    test('parses AIFF COMM/SSND headers', () {
      final bytes = _buildAiff(
        channels: 2,
        sampleRate: 48000,
        bits: 24,
        audioData: List.filled(2 * 2 * 3, 0),
      );
      final info = parseAiffInfo(bytes);
      expect(info.isAifc, isFalse);
      expect(info.compressionType, 'NONE');
      expect(info.encoding, AiffSampleEncoding.pcmBigEndian);
      expect(info.channels, 2);
      expect(info.sampleRate, 48000);
      expect(info.bitsPerSample, 24);
      expect(info.numFrames, 2);
      expect(info.frameCount, 2);
      expect(info.bytesPerSample, 3);
      expect(info.frameSize, 6);
      expect(info.duration.inMicroseconds, 42);
      expect(info.bitrateKbps, 2304);
    });

    test('skips odd-sized unknown chunks and SSND offset bytes', () {
      final audio = [0x12, 0x34, 0xED, 0xCC];
      final bytes = _buildAiff(
        audioData: audio,
        ssndOffset: 4,
        chunksBefore: [
          _chunk('ANNO', [65, 66, 67]),
          _chunk('FVER', [0xA2, 0x80, 0x51, 0x40]),
        ],
        chunksBetween: [_chunk('NAME', 'Song'.codeUnits)],
        chunksAfter: [
          _chunk('ID3 ', [0, 0, 0, 0]),
        ],
      );
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 1);
      expect(_wavSamples(wav), [0x1234, -0x1234]);
    });
  });

  group('decodeAiffToWav', () {
    test('converts 16-bit big-endian PCM stereo', () {
      final audio = [0x12, 0x34, 0xED, 0xCC, 0x7F, 0xFF, 0x80, 0x00];
      final bytes = _buildAiff(audioData: audio);
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 2);
      expect(_wavSamples(wav), [0x1234, -0x1234, 0x7FFF, -0x8000]);
    });

    test('converts 8-bit big-endian signed PCM', () {
      final bytes = _buildAiff(
        channels: 1,
        bits: 8,
        audioData: [0x00, 0x7F, 0x80, 0xFF],
      );
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 1, sampleRate: 44100, frames: 4);
      expect(_wavSamples(wav), [0, 32512, -32768, -256]);
    });

    test('converts 24-bit big-endian PCM', () {
      final audio = [
        0x12, 0x34, 0x00, 0xED, 0xCC, 0x00, // 0x1234, -0x1234 after >> 8
        0x7F, 0xFF, 0xFF, 0x80, 0x00, 0x00, // max, min
      ];
      final bytes = _buildAiff(bits: 24, audioData: audio);
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 2);
      expect(_wavSamples(wav), [0x1234, -0x1234, 32767, -32768]);
    });

    test('converts 32-bit big-endian PCM', () {
      final audio = [
        0x12, 0x34, 0x00, 0x00, // 0x1234
        0xED, 0xCC, 0x00, 0x00, // -0x1234
        0x7F, 0xFF, 0xFF, 0xFF, // 32767
        0x80, 0x00, 0x00, 0x00, // -32768
      ];
      final bytes = _buildAiff(bits: 32, audioData: audio);
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 2);
      expect(_wavSamples(wav), [0x1234, -0x1234, 32767, -32768]);
    });

    test('converts AIFC sowt little-endian 16-bit PCM', () {
      final bytes = _buildAiff(
        formType: 'AIFC',
        compressionType: 'sowt',
        audioData: [0x34, 0x12, 0xCC, 0xED],
      );
      final info = parseAiffInfo(bytes);
      expect(info.isAifc, isTrue);
      expect(info.encoding, AiffSampleEncoding.pcmLittleEndian);
      expect(info.compressionType, 'sowt');
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 1);
      expect(_wavSamples(wav), [0x1234, -0x1234]);
    });

    test('converts AIFC fl32 big-endian float', () {
      final floats = [0.5, -0.5, 1.0, -1.0, double.nan];
      final bd = ByteData(floats.length * 4);
      for (var i = 0; i < floats.length; i++) {
        bd.setFloat32(i * 4, floats[i], Endian.big);
      }
      final bytes = _buildAiff(
        formType: 'AIFC',
        compressionType: 'fl32',
        bits: 32,
        audioData: bd.buffer.asUint8List(),
      );
      final info = parseAiffInfo(bytes);
      expect(info.encoding, AiffSampleEncoding.floatBigEndian);
      expect(info.bitsPerSample, 32);
      expect(info.bytesPerSample, 4);
      expect(info.bitrateKbps, 2822);
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 2);
      expect(_wavSamples(wav), [16384, -16384, 32767, -32768]);
    });

    test('converts AIFC fl64 big-endian float', () {
      final floats = [0.25, -0.25, 0.0, 0.5];
      final bd = ByteData(floats.length * 8);
      for (var i = 0; i < floats.length; i++) {
        bd.setFloat64(i * 8, floats[i], Endian.big);
      }
      final bytes = _buildAiff(
        formType: 'AIFC',
        compressionType: 'fl64',
        bits: 64,
        audioData: bd.buffer.asUint8List(),
      );
      final info = parseAiffInfo(bytes);
      expect(info.bitsPerSample, 64);
      expect(info.bytesPerSample, 8);
      expect(info.bitrateKbps, 5645);
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 2);
      expect(_wavSamples(wav), [8192, -8192, 0, 16384]);
    });

    test('converts AIFC ulaw and alaw', () {
      final ulaw = _buildAiff(
        formType: 'AIFC',
        compressionType: 'ulaw',
        bits: 8,
        channels: 1,
        audioData: [0xFF, 0x00, 0x80],
      );
      final ulawInfo = parseAiffInfo(ulaw);
      expect(ulawInfo.encoding, AiffSampleEncoding.ulaw);
      expect(ulawInfo.bitsPerSample, 8);
      expect(ulawInfo.bytesPerSample, 1);
      final ulawWav = decodeAiffToWav(ulaw);
      _expectWavHeader(ulawWav, channels: 1, sampleRate: 44100, frames: 3);
      expect(_wavSamples(ulawWav), [0, -32124, 32124]);

      final alaw = _buildAiff(
        formType: 'AIFC',
        compressionType: 'alaw',
        bits: 8,
        channels: 1,
        audioData: [0xD5, 0x55, 0x2A, 0xAA],
      );
      final alawInfo = parseAiffInfo(alaw);
      expect(alawInfo.encoding, AiffSampleEncoding.alaw);
      final alawWav = decodeAiffToWav(alaw);
      _expectWavHeader(alawWav, channels: 1, sampleRate: 44100, frames: 4);
      expect(_wavSamples(alawWav), [8, -8, -32256, 32256]);
    });

    test('clamps declared frames to the available SSND data', () {
      final bytes = _buildAiff(
        numFrames: 10,
        audioData: [0x12, 0x34, 0xED, 0xCC],
      );
      final info = parseAiffInfo(bytes);
      expect(info.numFrames, 10);
      expect(info.frameCount, 1);
      final wav = decodeAiffToWav(bytes);
      _expectWavHeader(wav, channels: 2, sampleRate: 44100, frames: 1);
      expect(_wavSamples(wav), [0x1234, -0x1234]);
    });

    test('decodes a file on a background isolate', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_aiff_');
      addTearDown(() => dir.delete(recursive: true));
      final bytes = _buildAiff(audioData: [0x12, 0x34, 0xED, 0xCC]);
      final file = File('${dir.path}/tone.aiff');
      await file.writeAsBytes(bytes);
      final wav = await decodeAiffFileToWav(file.path);
      expect(wav, decodeAiffToWav(bytes));
    });
  });

  group('malformed AIFF', () {
    test('rejects non-FORM files and unsupported form types', () {
      expect(
        () => parseAiffInfo(Uint8List.fromList('RIFF....WAVE'.codeUnits)),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('FORM'),
          ),
        ),
      );
      expect(
        () => parseAiffInfo(
          _buildAiff(formType: 'WAVE', audioData: [0, 0, 0, 0]),
        ),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('Unsupported IFF form type'),
          ),
        ),
      );
      expect(
        () => parseAiffInfo(Uint8List(5)),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('too small'),
          ),
        ),
      );
    });

    test('reports missing or truncated chunks', () {
      expect(
        () => parseAiffInfo(
          _buildAiff(includeComm: false, audioData: [0, 0, 0, 0]),
        ),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('Missing COMM chunk'),
          ),
        ),
      );
      expect(
        () => parseAiffInfo(_buildAiff(includeSsnd: false, audioData: [])),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('Missing SSND chunk'),
          ),
        ),
      );
      final valid = _buildAiff(audioData: [0x12, 0x34, 0xED, 0xCC]);
      expect(
        () => parseAiffInfo(valid.sublist(0, 20)),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('Truncated "COMM" chunk'),
          ),
        ),
      );
      expect(
        () => parseAiffInfo(valid.sublist(0, valid.length - 2)),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('Truncated "SSND" chunk'),
          ),
        ),
      );
    });

    test('reports invalid COMM fields', () {
      final tooShort = _buildAiff(audioData: [0, 0, 0, 0]);
      final comm = _findChunk(tooShort, 'COMM');
      _setU32be(tooShort, comm + 4, 10);
      expect(
        () => parseAiffInfo(tooShort),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('Invalid COMM chunk'),
          ),
        ),
      );
      expect(
        () => parseAiffInfo(_buildAiff(sampleRate: 0, audioData: [0, 0, 0, 0])),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('invalid sample rate'),
          ),
        ),
      );
      expect(
        () => parseAiffInfo(_buildAiff(channels: 0, audioData: [])),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('channel count'),
          ),
        ),
      );
      expect(
        () => parseAiffInfo(_buildAiff(bits: 40, audioData: [0, 0, 0, 0])),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('unsupported sample size 40 bits'),
          ),
        ),
      );
    });

    test('reports invalid SSND data and empty audio', () {
      final badOffset = _buildAiff(audioData: [0x12, 0x34, 0xED, 0xCC]);
      final ssnd = _findChunk(badOffset, 'SSND');
      _setU32be(badOffset, ssnd + 8, 0xFFFF);
      expect(
        () => parseAiffInfo(badOffset),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('data offset'),
          ),
        ),
      );
      final empty = _buildAiff(audioData: [], numFrames: 0);
      expect(parseAiffInfo(empty).frameCount, 0);
      expect(
        () => decodeAiffToWav(empty),
        throwsA(
          isA<AiffFormatException>().having(
            (e) => e.message,
            'message',
            contains('no audio frames'),
          ),
        ),
      );
    });

    test('throws AiffUnsupportedException for unknown AIFC compression', () {
      final bytes = _buildAiff(
        formType: 'AIFC',
        compressionType: 'ima4',
        audioData: List.filled(16, 0),
      );
      expect(
        () => parseAiffInfo(bytes),
        throwsA(
          isA<AiffUnsupportedException>()
              .having((e) => e.compressionType, 'compressionType', 'ima4')
              .having((e) => e.message, 'message', contains('ima4')),
        ),
      );
      expect(
        () => decodeAiffToWav(bytes),
        throwsA(isA<AiffUnsupportedException>()),
      );
    });
  });

  group('probeTrackMetadata for AIFF', () {
    test('reads duration, sample rate, channels and bit depth', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_aiff_meta_');
      addTearDown(() => dir.delete(recursive: true));
      const sampleRate = 44100;
      const channels = 2;
      const bits = 16;
      const frames = sampleRate ~/ 4; // 0.25 s
      final audio = Uint8List(frames * channels * (bits ~/ 8));
      final bytes = _buildAiff(
        channels: channels,
        sampleRate: sampleRate,
        bits: bits,
        audioData: audio,
        chunksBefore: [
          _chunk('NAME', 'My Song'.codeUnits),
          _chunk('AUTH', 'My Artist'.codeUnits),
        ],
      );
      final file = File('${dir.path}/Artist - Tone.aiff');
      await file.writeAsBytes(bytes);

      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.title, 'My Song');
      expect(meta.artist, 'My Artist');
      expect(meta.sampleRate, sampleRate);
      expect(meta.channels, channels);
      expect(meta.bitDepth, bits);
      expect(meta.bitrate, 1411);
      expect(meta.duration!.inMilliseconds, closeTo(250, 5));
    });

    test('reads compressed AIFC properties', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_aifc_meta_');
      addTearDown(() => dir.delete(recursive: true));
      const sampleRate = 48000;
      const channels = 2;
      const frames = 12000; // 0.25 s
      final audio = Uint8List(frames * channels * 4); // fl32
      final bytes = _buildAiff(
        formType: 'AIFC',
        compressionType: 'fl32',
        channels: channels,
        sampleRate: sampleRate,
        bits: 32,
        audioData: audio,
      );
      final file = File('${dir.path}/tone.aifc');
      await file.writeAsBytes(bytes);

      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.sampleRate, sampleRate);
      expect(meta.channels, channels);
      expect(meta.bitDepth, 32);
      expect(meta.bitrate, 3072);
      expect(meta.duration!.inMilliseconds, closeTo(250, 5));
    });
  });
}

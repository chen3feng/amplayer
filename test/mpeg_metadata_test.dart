import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:amplayer/utils/metadata.dart';

Uint8List _mpegFrames(List<int> header, int frameLength, int count) {
  final out = Uint8List(count * frameLength);
  for (var i = 0; i < count; i++) {
    out.setRange(i * frameLength, i * frameLength + 4, header);
  }
  return out;
}

void main() {
  test('probeTrackMetadata reads MPEG-1 Layer II (.mp2) frames', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_mp2_');
    addTearDown(() => dir.delete(recursive: true));
    // 100 CBR MPEG-1 Layer II frames: 128 kbps, 44.1 kHz, stereo, no padding.
    final bytes = _mpegFrames([0xFF, 0xFD, 0x80, 0x00], 417, 100);
    final file = File('${dir.path}/tone.mp2');
    await file.writeAsBytes(bytes);

    final meta = await probeTrackMetadata(file.path);
    expect(meta, isNotNull);
    expect(meta!.sampleRate, 44100);
    expect(meta.channels, 2);
    expect(meta.bitrate, 128);
    expect(meta.bitDepth, isNull);
    final expectedMs = 100 * 1152 / 44100 * 1000;
    expect(meta.duration!.inMilliseconds, closeTo(expectedMs, 5));
  });

  test('probeTrackMetadata reads MPEG-1 Layer I (.mp1) frames', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_mp1_');
    addTearDown(() => dir.delete(recursive: true));
    // 100 CBR MPEG-1 Layer I frames: 320 kbps, 44.1 kHz, stereo, no padding.
    final bytes = _mpegFrames([0xFF, 0xFF, 0xA0, 0x00], 348, 100);
    final file = File('${dir.path}/tone.mp1');
    await file.writeAsBytes(bytes);

    final meta = await probeTrackMetadata(file.path);
    expect(meta, isNotNull);
    expect(meta!.sampleRate, 44100);
    expect(meta.channels, 2);
    expect(meta.bitrate, 320);
    expect(meta.bitDepth, isNull);
    final expectedMs = 100 * 384 / 44100 * 1000;
    expect(meta.duration!.inMilliseconds, closeTo(expectedMs, 5));
  });

  test(
    'MPEG probe skips ID3v2 tags, trailing ID3v1 and detects mono',
    () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_mp2_tags_');
      addTearDown(() => dir.delete(recursive: true));
      // ID3v2.3 header with a 10-byte body.
      final id3v2 = Uint8List.fromList([
        ...'ID3'.codeUnits,
        3,
        0,
        0,
        0,
        0,
        0,
        10,
        ...List.filled(10, 0),
      ]);
      // Mono MPEG-1 Layer II (mode bits 11 in byte 3).
      final frames = _mpegFrames([0xFF, 0xFD, 0x80, 0xC0], 417, 50);
      final id3v1 = Uint8List(128)..setRange(0, 3, 'TAG'.codeUnits);
      final bytes = Uint8List.fromList([...id3v2, ...frames, ...id3v1]);
      final file = File('${dir.path}/mono.mp2');
      await file.writeAsBytes(bytes);

      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.sampleRate, 44100);
      expect(meta.channels, 1);
      expect(meta.bitrate, 128);
      final expectedMs = 50 * 1152 / 44100 * 1000;
      expect(meta.duration!.inMilliseconds, closeTo(expectedMs, 5));
    },
  );

  test('malformed MPEG files do not throw from probeTrackMetadata', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_bad_mpeg_');
    addTearDown(() => dir.delete(recursive: true));
    final truncated = File('${dir.path}/bad.mp2');
    await truncated.writeAsBytes(Uint8List.fromList([0xFF, 0xFD, 0x80, 0x00]));
    // A lone frame header is ignored by the MPEG probe; probing completes.
    await expectLater(probeTrackMetadata(truncated.path), completes);

    final garbage = File('${dir.path}/garbage.mp2');
    await garbage.writeAsBytes(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]));
    expect(await probeTrackMetadata(garbage.path), isNull);
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/models/track.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/metadata.dart';
import 'package:amplayer/utils/replaygain.dart';
import 'package:amplayer/widgets/main_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

Uint8List _u32le(int v) => Uint8List.fromList([
  v & 0xFF,
  (v >> 8) & 0xFF,
  (v >> 16) & 0xFF,
  (v >> 24) & 0xFF,
]);

Uint8List _syncSafe(int v) => Uint8List.fromList([
  (v >> 21) & 0x7F,
  (v >> 14) & 0x7F,
  (v >> 7) & 0x7F,
  v & 0x7F,
]);

Uint8List _frame(String id, List<int> payload, {required int version}) {
  final out = BytesBuilder()..add(ascii.encode(id));
  final len = payload.length;
  if (version == 2) {
    out.add([(len >> 16) & 0xFF, (len >> 8) & 0xFF, len & 0xFF]);
  } else if (version == 3) {
    out.add([
      (len >> 24) & 0xFF,
      (len >> 16) & 0xFF,
      (len >> 8) & 0xFF,
      len & 0xFF,
    ]);
    out.add([0, 0]);
  } else {
    out.add(_syncSafe(len));
    out.add([0, 0]);
  }
  out.add(payload);
  return out.toBytes();
}

Uint8List _txxx(String description, String value, {int encoding = 0}) {
  final out = BytesBuilder()..add([encoding]);
  if (encoding == 1 || encoding == 2) {
    final be = encoding == 2;
    void addUtf16(String s, {required bool bom}) {
      if (encoding == 1 && bom) out.add([0xFF, 0xFE]);
      for (final unit in s.codeUnits) {
        if (be) {
          out.add([(unit >> 8) & 0xFF, unit & 0xFF]);
        } else {
          out.add([unit & 0xFF, (unit >> 8) & 0xFF]);
        }
      }
    }

    addUtf16(description, bom: true);
    out.add([0, 0]);
    addUtf16(value, bom: true);
  } else {
    final descBytes = encoding == 3
        ? utf8.encode(description)
        : latin1.encode(description);
    final valueBytes = encoding == 3
        ? utf8.encode(value)
        : latin1.encode(value);
    out.add(descBytes);
    out.add([0]);
    out.add(valueBytes);
  }
  return out.toBytes();
}

Uint8List _id3v2File(List<List<int>> frames) {
  final body = BytesBuilder();
  for (final frame in frames) {
    body.add(frame);
  }
  final bytes = body.toBytes();
  final out = BytesBuilder()
    ..add([0x49, 0x44, 0x33, 3, 0, 0])
    ..add(_syncSafe(bytes.length))
    ..add(bytes)
    ..add(List<int>.filled(256, 0xFF));
  return out.toBytes();
}

Uint8List _vorbisComments(List<String> comments, {String vendor = 'amplayer'}) {
  final out = BytesBuilder();
  final vendorBytes = utf8.encode(vendor);
  out.add(_u32le(vendorBytes.length));
  out.add(vendorBytes);
  out.add(_u32le(comments.length));
  for (final comment in comments) {
    final bytes = utf8.encode(comment);
    out.add(_u32le(bytes.length));
    out.add(bytes);
  }
  return out.toBytes();
}

Uint8List _flacFile(List<String> comments) {
  final body = ByteData(34);
  final packed =
      (BigInt.from(44100) << 44) |
      (BigInt.from(1) << 41) | // 2 channels
      (BigInt.from(15) << 36); // 16 bits
  body.setUint64(10, packed.toInt(), Endian.big);
  final commentsBytes = _vorbisComments(comments);
  final out = BytesBuilder()
    ..add(ascii.encode('fLaC'))
    ..add([0x00, 0x00, 0x00, 0x22]) // STREAMINFO (not last, 34 bytes)
    ..add(body.buffer.asUint8List())
    ..add([
      0x84, // last block, VORBIS_COMMENT
      (commentsBytes.length >> 16) & 0xFF,
      (commentsBytes.length >> 8) & 0xFF,
      commentsBytes.length & 0xFF,
    ])
    ..add(commentsBytes);
  return out.toBytes();
}

Uint8List _oggPage(
  List<int> packet, {
  required int sequence,
  int headerType = 0,
}) {
  final segments = <int>[];
  if (packet.isEmpty) {
    segments.add(0);
  } else {
    var remaining = packet.length;
    while (remaining > 0) {
      final len = min(255, remaining);
      segments.add(len);
      remaining -= len;
    }
    if (segments.last == 255) segments.add(0);
  }
  expect(segments.length, lessThanOrEqualTo(255));
  final out = BytesBuilder()
    ..add([0x4F, 0x67, 0x67, 0x53, 0, headerType])
    ..add(List<int>.filled(8, 0)) // granule position
    ..add([1, 0, 0, 0]) // serial
    ..add([
      sequence & 0xFF,
      (sequence >> 8) & 0xFF,
      (sequence >> 16) & 0xFF,
      (sequence >> 24) & 0xFF,
    ])
    ..add([0, 0, 0, 0]) // CRC (not validated by the parser)
    ..add([segments.length])
    ..add(segments)
    ..add(packet);
  return out.toBytes();
}

Uint8List _oggOpusFile(List<String> comments) {
  final opusHead = <int>[
    ...ascii.encode('OpusHead'),
    1, // version
    2, // channels
    0, 0, // pre-skip
    0x80, 0xBB, 0, 0, // input sample rate (48000)
    0, 0, // output gain
    0, // mapping family
  ];
  final opusTags = <int>[
    ...ascii.encode('OpusTags'),
    ..._vorbisComments(comments),
  ];
  return Uint8List.fromList([
    ..._oggPage(opusHead, sequence: 0, headerType: 2),
    ..._oggPage(opusTags, sequence: 1),
  ]);
}

Uint8List _oggVorbisFile(List<String> comments) {
  final ident = <int>[
    0x01,
    ...ascii.encode('vorbis'),
    0, 0, 0, 0, // version
    2, // channels at offset 11
  ];
  final commentHeader = <int>[
    0x03,
    ...ascii.encode('vorbis'),
    ..._vorbisComments(comments),
  ];
  return Uint8List.fromList([
    ..._oggPage(ident, sequence: 0, headerType: 2),
    ..._oggPage(commentHeader, sequence: 1),
  ]);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ReplayGain value parsing', () {
    test('parseReplayGainGain accepts dB suffix, signs and comma decimals', () {
      expect(parseReplayGainGain('-7.23 dB'), closeTo(-7.23, 1e-9));
      expect(parseReplayGainGain('+2.50dB'), closeTo(2.5, 1e-9));
      expect(parseReplayGainGain(' 1.0 '), closeTo(1.0, 1e-9));
      expect(parseReplayGainGain('-7,23 dB'), closeTo(-7.23, 1e-9));
      expect(parseReplayGainGain('0'), 0.0);
    });

    test('parseReplayGainGain ignores invalid values', () {
      expect(parseReplayGainGain(''), isNull);
      expect(parseReplayGainGain('   '), isNull);
      expect(parseReplayGainGain('dB'), isNull);
      expect(parseReplayGainGain('loud'), isNull);
      expect(parseReplayGainGain('NaN'), isNull);
      expect(parseReplayGainGain('Infinity'), isNull);
      expect(parseReplayGainGain('-Infinity dB'), isNull);
    });

    test('parseReplayGainPeak accepts positive linear values only', () {
      expect(parseReplayGainPeak('0.9883'), closeTo(0.9883, 1e-9));
      expect(parseReplayGainPeak(' 1 '), 1.0);
      expect(parseReplayGainPeak('0,5'), 0.5);
      expect(parseReplayGainPeak('0'), isNull);
      expect(parseReplayGainPeak('-0.5'), isNull);
      expect(parseReplayGainPeak('abc'), isNull);
      expect(parseReplayGainPeak('NaN'), isNull);
      expect(parseReplayGainPeak('Infinity'), isNull);
    });
  });

  group('ID3v2 TXXX ReplayGain parsing', () {
    test('reads v2.3 TXXX frames case-insensitively', () {
      final body = Uint8List.fromList([
        ..._frame(
          'TXXX',
          _txxx('REPLAYGAIN_TRACK_GAIN', '-7.23 dB'),
          version: 3,
        ),
        ..._frame(
          'TXXX',
          _txxx('replaygain_track_peak', '0.9883', encoding: 3),
          version: 3,
        ),
        ..._frame(
          'TXXX',
          _txxx('REPLAYGAIN_ALBUM_GAIN', '+2.50 dB', encoding: 1),
          version: 3,
        ),
        ..._frame(
          'TXXX',
          _txxx('REPLAYGAIN_ALBUM_PEAK', '0.877', encoding: 1),
          version: 3,
        ),
      ]);
      final tags = parseReplayGainId3v2(body, 3);
      expect(tags.trackGainDb, closeTo(-7.23, 1e-9));
      expect(tags.trackPeak, closeTo(0.9883, 1e-9));
      expect(tags.albumGainDb, closeTo(2.5, 1e-9));
      expect(tags.albumPeak, closeTo(0.877, 1e-9));
    });

    test('reads v2.4 syncsafe frames and ignores invalid values', () {
      final body = Uint8List.fromList([
        ..._frame(
          'TXXX',
          _txxx('REPLAYGAIN_TRACK_GAIN', 'nonsense'),
          version: 4,
        ),
        ..._frame(
          'TXXX',
          _txxx('REPLAYGAIN_TRACK_GAIN', '-3.5 dB'),
          version: 4,
        ),
        ..._frame('TXXX', _txxx('REPLAYGAIN_TRACK_PEAK', '-1'), version: 4),
        ..._frame('TXXX', _txxx('REPLAYGAIN_ALBUM_GAIN', ''), version: 4),
      ]);
      final tags = parseReplayGainId3v2(body, 4);
      expect(tags.trackGainDb, closeTo(-3.5, 1e-9));
      expect(tags.trackPeak, isNull);
      expect(tags.albumGainDb, isNull);
      expect(tags.albumPeak, isNull);
      expect(tags.isEmpty, isFalse);
    });

    test('reads v2.2 TXX frames and unrelated TXXX frames', () {
      final body = Uint8List.fromList([
        ..._frame(
          'TXX',
          _txxx('REPLAYGAIN_TRACK_GAIN', '-4.00 dB'),
          version: 2,
        ),
        ..._frame('TXX', _txxx('REPLAYGAIN_TRACK_PEAK', '0.75'), version: 2),
        ..._frame('TXX', _txxx('SOMETHING_ELSE', 'value'), version: 2),
      ]);
      final tags = parseReplayGainId3v2(body, 2);
      expect(tags.trackGainDb, closeTo(-4.0, 1e-9));
      expect(tags.trackPeak, closeTo(0.75, 1e-9));
      expect(tags.albumGainDb, isNull);
      expect(tags.albumPeak, isNull);
    });

    test('malformed frames do not throw', () {
      final body = Uint8List.fromList([
        ..._frame('TXXX', [0, 0x41], version: 3), // missing value
        ..._frame('TXXX', [0], version: 3), // just encoding
        ..._frame('TXXX', [1, 0xFF, 0xFE], version: 3), // empty UTF-16
        ..._frame('TXXX', _txxx('REPLAYGAIN_TRACK_GAIN', '-1 dB'), version: 3),
      ]);
      final tags = parseReplayGainId3v2(body, 3);
      expect(tags.trackGainDb, closeTo(-1.0, 1e-9));
    });
  });

  group('Vorbis comment and container ReplayGain parsing', () {
    test('parses Vorbis comment block fields', () {
      final data = _vorbisComments([
        'TITLE=Song',
        'REPLAYGAIN_TRACK_GAIN=-6.50 dB',
        'replaygain_track_peak=0.9123',
        'REPLAYGAIN_ALBUM_GAIN=-5.25 dB',
        'REPLAYGAIN_ALBUM_PEAK=0.9876',
        'REPLAYGAIN_TRACK_GAIN=bad',
      ]);
      final tags = parseReplayGainVorbisComments(data);
      expect(tags.trackGainDb, closeTo(-6.5, 1e-9));
      expect(tags.trackPeak, closeTo(0.9123, 1e-9));
      expect(tags.albumGainDb, closeTo(-5.25, 1e-9));
      expect(tags.albumPeak, closeTo(0.9876, 1e-9));
    });

    test('handles invalid and truncated Vorbis comment data safely', () {
      expect(parseReplayGainVorbisComments(Uint8List(0)).isEmpty, isTrue);
      expect(
        parseReplayGainVorbisComments(
          Uint8List.fromList([0xFF, 0xFF, 0xFF, 0x7F]),
        ).isEmpty,
        isTrue,
      );
      final truncatedVendor = Uint8List.fromList([..._u32le(100), 0x41, 0x42]);
      expect(parseReplayGainVorbisComments(truncatedVendor).isEmpty, isTrue);

      // Claims many comments but ends after the first.
      final out = BytesBuilder()
        ..add(_u32le(0))
        ..add(_u32le(9999));
      final comment = utf8.encode('REPLAYGAIN_TRACK_GAIN=-2 dB');
      out.add(_u32le(comment.length));
      out.add(comment);
      final tags = parseReplayGainVorbisComments(out.toBytes());
      expect(tags.trackGainDb, closeTo(-2.0, 1e-9));

      // Length points past the end of the buffer.
      final badLen = BytesBuilder()
        ..add(_u32le(0))
        ..add(_u32le(1))
        ..add(_u32le(1000))
        ..add(utf8.encode('REPLAYGAIN_TRACK_GAIN=-2 dB'));
      expect(parseReplayGainVorbisComments(badLen.toBytes()).isEmpty, isTrue);
    });

    test(
      'probeTrackMetadata reads FLAC VORBIS_COMMENT ReplayGain tags',
      () async {
        final dir = await Directory.systemTemp.createTemp('amplayer_rg_flac_');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/tone.flac');
        await file.writeAsBytes(
          _flacFile([
            'REPLAYGAIN_TRACK_GAIN=-7.23 dB',
            'REPLAYGAIN_TRACK_PEAK=0.9883',
            'REPLAYGAIN_ALBUM_GAIN=-6.00 dB',
            'REPLAYGAIN_ALBUM_PEAK=0.9400',
          ]),
        );
        final meta = await probeTrackMetadata(file.path);
        expect(meta, isNotNull);
        expect(meta!.replayGainTrackDb, closeTo(-7.23, 1e-9));
        expect(meta.replayGainTrackPeak, closeTo(0.9883, 1e-9));
        expect(meta.replayGainAlbumDb, closeTo(-6.0, 1e-9));
        expect(meta.replayGainAlbumPeak, closeTo(0.94, 1e-9));
      },
    );

    test('probeTrackMetadata reads Ogg OpusTags ReplayGain fields', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_rg_opus_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/tone.opus');
      await file.writeAsBytes(
        _oggOpusFile([
          'REPLAYGAIN_TRACK_GAIN=-5.10 dB',
          'REPLAYGAIN_TRACK_PEAK=0.8123',
          'REPLAYGAIN_ALBUM_GAIN=-4.80 dB',
          'REPLAYGAIN_ALBUM_PEAK=0.9000',
        ]),
      );
      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.replayGainTrackDb, closeTo(-5.1, 1e-9));
      expect(meta.replayGainTrackPeak, closeTo(0.8123, 1e-9));
      expect(meta.replayGainAlbumDb, closeTo(-4.8, 1e-9));
      expect(meta.replayGainAlbumPeak, closeTo(0.9, 1e-9));
    });

    test('probeTrackMetadata reads Ogg Vorbis comment header', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_rg_vorbis_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/tone.ogg');
      await file.writeAsBytes(
        _oggVorbisFile([
          'REPLAYGAIN_TRACK_GAIN=-8.00 dB',
          'REPLAYGAIN_TRACK_PEAK=0.7000',
        ]),
      );
      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.replayGainTrackDb, closeTo(-8.0, 1e-9));
      expect(meta.replayGainTrackPeak, closeTo(0.7, 1e-9));
      expect(meta.replayGainAlbumDb, isNull);
      expect(meta.replayGainAlbumPeak, isNull);
    });

    test('probeTrackMetadata reads ID3v2 TXXX from an MP3 file', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_rg_mp3_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/tone.mp3');
      await file.writeAsBytes(
        _id3v2File([
          _frame(
            'TXXX',
            _txxx('REPLAYGAIN_TRACK_GAIN', '-7.23 dB'),
            version: 3,
          ),
          _frame('TXXX', _txxx('REPLAYGAIN_TRACK_PEAK', '0.9883'), version: 3),
          _frame('TIT2', [0, ...latin1.encode('Tagged Song')], version: 3),
        ]),
      );
      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.title, 'Tagged Song');
      expect(meta.replayGainTrackDb, closeTo(-7.23, 1e-9));
      expect(meta.replayGainTrackPeak, closeTo(0.9883, 1e-9));
    });
  });

  group('ReplayGain multiplier', () {
    test('off returns unity', () {
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.off,
          trackGainDb: -12,
          albumGainDb: -6,
        ),
        1.0,
      );
    });

    test('track and album modes choose gain with fallback', () {
      final t = Track(
        id: '1',
        title: 'T',
        artist: 'A',
        path: '/x.mp3',
        replayGainTrackDb: -6,
        replayGainAlbumDb: -12,
      );
      expect(
        replayGainMultiplierForTrack(t, ReplayGainMode.track),
        closeTo(0.501187, 1e-5),
      );
      expect(
        replayGainMultiplierForTrack(t, ReplayGainMode.album),
        closeTo(0.2511886, 1e-5),
      );

      final albumOnly = Track(
        id: '2',
        title: 'T',
        artist: 'A',
        path: '/y.mp3',
        replayGainAlbumDb: -12,
      );
      expect(
        replayGainMultiplierForTrack(albumOnly, ReplayGainMode.track),
        closeTo(0.2511886, 1e-5),
      );

      final trackOnly = Track(
        id: '3',
        title: 'T',
        artist: 'A',
        path: '/z.mp3',
        replayGainTrackDb: -6,
      );
      expect(
        replayGainMultiplierForTrack(trackOnly, ReplayGainMode.album),
        closeTo(0.501187, 1e-5),
      );

      final noTags = Track(id: '4', title: 'T', artist: 'A', path: '/n.mp3');
      expect(replayGainMultiplierForTrack(noTags, ReplayGainMode.track), 1.0);
      expect(replayGainMultiplierForTrack(noTags, ReplayGainMode.album), 1.0);
      expect(replayGainMultiplierForTrack(null, ReplayGainMode.track), 1.0);
    });

    test('non-finite gains fall back to unity', () {
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.track,
          trackGainDb: double.nan,
        ),
        1.0,
      );
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.track,
          trackGainDb: double.infinity,
        ),
        1.0,
      );
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.album,
          albumGainDb: double.negativeInfinity,
        ),
        1.0,
      );
    });

    test('clipping guard caps boost so multiplier * peak <= 1.0', () {
      // +6 dB is ~1.995x; peak 0.8 caps the multiplier at 1.25.
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.track,
          trackGainDb: 6,
          trackPeak: 0.8,
        ),
        closeTo(1.25, 1e-9),
      );
      // Negative gains are not limited by a low peak.
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.track,
          trackGainDb: -6,
          trackPeak: 0.5,
        ),
        closeTo(0.501187, 1e-5),
      );
      // Invalid peaks are ignored instead of breaking playback.
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.track,
          trackGainDb: 6,
          trackPeak: 0,
        ),
        closeTo(1.99526, 1e-4),
      );
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.track,
          trackGainDb: 6,
          trackPeak: -1,
        ),
        closeTo(1.99526, 1e-4),
      );
      // Uses the peak for the selected gain, falling back to the other.
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.album,
          albumGainDb: 6,
          trackPeak: 0.5,
          albumPeak: 0.8,
        ),
        closeTo(1.25, 1e-9),
      );
      expect(
        replayGainMultiplier(
          mode: ReplayGainMode.album,
          albumGainDb: 6,
          trackPeak: 0.8,
        ),
        closeTo(1.25, 1e-9),
      );
    });
  });

  group('Track metadata and JSON', () {
    test('applyMetadata copies ReplayGain fields and persists them', () {
      final t = Track.fromPath('/music/song.flac');
      expect(t.replayGainTrackDb, isNull);
      t.applyMetadata(
        const TrackMetadata(
          title: 'Song',
          replayGainTrackDb: -7.23,
          replayGainTrackPeak: 0.9883,
          replayGainAlbumDb: -6.0,
          replayGainAlbumPeak: 0.94,
        ),
      );
      expect(t.replayGainTrackDb, closeTo(-7.23, 1e-9));
      expect(t.replayGainTrackPeak, closeTo(0.9883, 1e-9));
      expect(t.replayGainAlbumDb, closeTo(-6.0, 1e-9));
      expect(t.replayGainAlbumPeak, closeTo(0.94, 1e-9));

      final json = jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>;
      final restored = Track.fromJson(json);
      expect(restored.replayGainTrackDb, closeTo(-7.23, 1e-9));
      expect(restored.replayGainTrackPeak, closeTo(0.9883, 1e-9));
      expect(restored.replayGainAlbumDb, closeTo(-6.0, 1e-9));
      expect(restored.replayGainAlbumPeak, closeTo(0.94, 1e-9));

      // Tracks without ReplayGain omit the fields and stay null.
      final plain = Track.fromJson({
        'id': 'p',
        'title': 'P',
        'artist': 'A',
        'path': '/p.mp3',
      });
      expect(plain.replayGainTrackDb, isNull);
      expect(plain.replayGainTrackPeak, isNull);
      expect(plain.toJson().containsKey('replayGainTrackDb'), isFalse);
    });

    test('applyMetadata ignores invalid peak values', () {
      final t = Track(id: '1', title: 'T', artist: 'A', path: '/x.mp3');
      t.applyMetadata(
        const TrackMetadata(
          replayGainTrackPeak: -0.5,
          replayGainAlbumPeak: 0,
          replayGainTrackDb: double.nan,
        ),
      );
      expect(t.replayGainTrackPeak, isNull);
      expect(t.replayGainAlbumPeak, isNull);
      expect(t.replayGainTrackDb, isNull);
    });
  });

  group('PlayerController ReplayGain', () {
    test('mode persists and multiplies the engine gain only', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      c.playlist.clear();
      c.playlist.add(
        Track(
          id: 'rg',
          title: 'Tagged',
          artist: 'Artist',
          path: '/music/tagged.mp3',
          duration: const Duration(minutes: 3),
          replayGainTrackDb: -6,
          replayGainTrackPeak: 0.99,
          replayGainAlbumDb: -12,
          replayGainAlbumPeak: 0.95,
        ),
      );
      c.setVolume(0.8);
      await c.playIndex(0);

      expect(c.replayGainMode, ReplayGainMode.off);
      expect(c.engineGain, closeTo(0.8, 1e-9));

      c.setReplayGainMode(ReplayGainMode.track);
      expect(c.replayGainMode, ReplayGainMode.track);
      expect(prefs.getString('replayGainMode'), 'track');
      expect(c.engineGain, closeTo(0.8 * 0.501187, 1e-5));
      expect(c.volume, closeTo(0.8, 1e-9));
      expect(prefs.getDouble('volume'), closeTo(0.8, 1e-9));

      c.setReplayGainMode(ReplayGainMode.album);
      expect(prefs.getString('replayGainMode'), 'album');
      expect(c.engineGain, closeTo(0.8 * 0.2511886, 1e-5));
      expect(c.volume, closeTo(0.8, 1e-9));

      c.toggleMute();
      expect(c.engineGain, 0.0);
      c.toggleMute();
      expect(c.engineGain, closeTo(0.8 * 0.2511886, 1e-5));

      // A fresh controller restores both the mode and the track's tags.
      final restored = PlayerController(prefs, bindAudio: false);
      addTearDown(restored.dispose);
      expect(restored.replayGainMode, ReplayGainMode.album);
      expect(restored.currentTrack?.replayGainAlbumDb, closeTo(-12, 1e-9));
      expect(restored.engineGain, closeTo(0.8 * 0.2511886, 1e-5));

      restored.setReplayGainMode(ReplayGainMode.off);
      expect(prefs.getString('replayGainMode'), 'off');
      expect(restored.engineGain, closeTo(0.8, 1e-5));
    });

    test('invalid persisted mode falls back to off', () async {
      SharedPreferences.setMockInitialValues({'replayGainMode': 'bogus'});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      expect(c.replayGainMode, ReplayGainMode.off);
      expect(c.engineGain, closeTo(0.8, 1e-9));
    });

    testWidgets('fadeout ramps on top of ReplayGain without touching volume', (
      tester,
    ) async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.playlist.clear();
      c.playlist.add(
        Track(
          id: 'rg',
          title: 'Tagged',
          artist: 'Artist',
          path: '/music/tagged.mp3',
          duration: const Duration(minutes: 3),
          replayGainTrackDb: -6,
        ),
      );
      c.setVolume(0.8);
      await c.playIndex(0);
      c.setReplayGainMode(ReplayGainMode.track);
      final base = c.engineGain;

      await c.stopWithFade();
      expect(c.fadingOut, isTrue);
      await tester.pump(const Duration(seconds: 1));
      expect(c.engineGain, closeTo(base * (2 / 3), 1e-5));
      expect(c.volume, closeTo(0.8, 1e-9));

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(c.fadingOut, isFalse);
      expect(c.playing, isFalse);
      expect(c.volume, closeTo(0.8, 1e-9));
      // After the fade ramp finishes the ReplayGain multiplier remains.
      expect(c.engineGain, closeTo(base, 1e-5));
    });

    test(
      'current track picks up ReplayGain from async metadata probing',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final dir = await Directory.systemTemp.createTemp('amplayer_rg_ctrl_');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/probed.mp3');
        await file.writeAsBytes(
          _id3v2File([
            _frame(
              'TXXX',
              _txxx('REPLAYGAIN_TRACK_GAIN', '-6.00 dB'),
              version: 3,
            ),
          ]),
        );

        final c = PlayerController(prefs, bindAudio: false);
        addTearDown(c.dispose);
        c.setVolume(0.8);
        c.setReplayGainMode(ReplayGainMode.track);
        c.clearPlaylist();
        c.addFiles([file.path]);
        expect(c.playlist.single.replayGainTrackDb, isNull);
        expect(c.engineGain, closeTo(0.8, 1e-9));

        final deadline = DateTime.now().add(const Duration(seconds: 10));
        while (c.playlist.single.replayGainTrackDb == null &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(c.playlist.single.replayGainTrackDb, closeTo(-6.0, 1e-9));
        expect(c.engineGain, closeTo(0.8 * 0.501187, 1e-5));
        expect(c.volume, closeTo(0.8, 1e-9));
      },
    );

    testWidgets('main menu exposes and persists ReplayGain modes', (
      tester,
    ) async {
      final c = await _testController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AnimatedBuilder(
                animation: c,
                builder: (_, _) => MainWindow(c: c),
              ),
            ),
          ),
        ),
      );

      bool isChecked(String label) {
        final item = find.ancestor(
          of: find.text(label),
          matching: find.byType(PopupMenuItem<String>),
        );
        expect(item, findsOneWidget);
        return find
            .descendant(of: item, matching: find.text('•'))
            .evaluate()
            .isNotEmpty;
      }

      Future<void> openMenu() async {
        await tester.tap(find.byTooltip('Main menu').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await openMenu();
      expect(find.text('ReplayGain: Off'), findsOneWidget);
      expect(find.text('ReplayGain: Track'), findsOneWidget);
      expect(find.text('ReplayGain: Album'), findsOneWidget);
      expect(isChecked('ReplayGain: Off'), isTrue);
      expect(isChecked('ReplayGain: Track'), isFalse);
      expect(isChecked('ReplayGain: Album'), isFalse);

      await tester.ensureVisible(find.text('ReplayGain: Track'));
      await tester.pump();
      await tester.tap(find.text('ReplayGain: Track'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.replayGainMode, ReplayGainMode.track);

      await openMenu();
      expect(isChecked('ReplayGain: Off'), isFalse);
      expect(isChecked('ReplayGain: Track'), isTrue);
      expect(isChecked('ReplayGain: Album'), isFalse);

      await tester.ensureVisible(find.text('ReplayGain: Album'));
      await tester.pump();
      await tester.tap(find.text('ReplayGain: Album'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.replayGainMode, ReplayGainMode.album);

      await openMenu();
      expect(isChecked('ReplayGain: Track'), isFalse);
      expect(isChecked('ReplayGain: Album'), isTrue);

      await tester.ensureVisible(find.text('ReplayGain: Off'));
      await tester.pump();
      await tester.tap(find.text('ReplayGain: Off'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.replayGainMode, ReplayGainMode.off);
    });
  });
}

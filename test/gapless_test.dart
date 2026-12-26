import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/models/track.dart';
import 'package:amplayer/skin.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/gapless.dart';
import 'package:amplayer/utils/metadata.dart';
import 'package:amplayer/utils/playlist_io.dart';
import 'package:amplayer/utils/replaygain.dart';
import 'package:amplayer/widgets/main_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false)..playlist.clear();
}

Track _track(String id, String title, {Duration? duration}) => Track(
  id: id,
  title: title,
  artist: 'Artist',
  path: '/music/$id.mp3',
  duration: duration ?? const Duration(minutes: 4),
);

// ---------------------------------------------------------------------------
// Synthetic MP3 / ID3v2 builders for parser tests
// ---------------------------------------------------------------------------

/// One MPEG-1 Layer III frame (128 kbps, 44.1 kHz, stereo, 417 bytes) with an
/// optional Xing/Info header and LAME tag.
Uint8List _mp3Frame({
  String? xingTag,
  int frames = 1000,
  String? lame,
  int delay = 0,
  int padding = 0,
}) {
  const frameLen = 417;
  const xingOffset = 36; // 4-byte header + 32-byte stereo side info
  const lameOffset = xingOffset + 8 + 4;
  final b = Uint8List(frameLen);
  b[0] = 0xFF;
  b[1] = 0xFB;
  b[2] = 0x90;
  b[3] = 0x00;
  if (xingTag != null) {
    b.setRange(xingOffset, xingOffset + 4, latin1.encode(xingTag));
    // Xing flags: frames field present.
    b[xingOffset + 7] = 0x01;
    b[xingOffset + 8] = (frames >> 24) & 0xFF;
    b[xingOffset + 9] = (frames >> 16) & 0xFF;
    b[xingOffset + 10] = (frames >> 8) & 0xFF;
    b[xingOffset + 11] = frames & 0xFF;
    if (lame != null) {
      final enc = latin1.encode(lame);
      b.setRange(lameOffset, lameOffset + enc.length, enc);
      b[lameOffset + 21] = (delay >> 4) & 0xFF;
      b[lameOffset + 22] =
          ((delay & 0x0F) << 4) | ((padding >> 8) & 0x0F);
      b[lameOffset + 23] = padding & 0xFF;
    }
  }
  return b;
}

List<int> _syncSafe(int n) => [
  (n >> 21) & 0x7F,
  (n >> 14) & 0x7F,
  (n >> 7) & 0x7F,
  n & 0x7F,
];

Uint8List _id3Frame(String id, List<int> payload, {int version = 4}) {
  final size = payload.length;
  final out = <int>[...latin1.encode(id)];
  if (version == 2) {
    out.addAll([(size >> 16) & 0xFF, (size >> 8) & 0xFF, size & 0xFF]);
  } else if (version == 3) {
    out.addAll([
      (size >> 24) & 0xFF,
      (size >> 16) & 0xFF,
      (size >> 8) & 0xFF,
      size & 0xFF,
    ]);
  } else {
    out.addAll(_syncSafe(size));
  }
  if (version != 2) out.addAll([0, 0]); // frame flags
  out.addAll(payload);
  return Uint8List.fromList(out);
}

Uint8List _id3Tag(List<Uint8List> frames, {int version = 4, int flags = 0}) {
  final body = <int>[];
  for (final f in frames) {
    body.addAll(f);
  }
  final out = <int>[
    ...latin1.encode('ID3'),
    version,
    0,
    flags,
    ..._syncSafe(body.length),
    ...body,
  ];
  return Uint8List.fromList(out);
}

Uint8List _txxxPayload(String desc, String value) => Uint8List.fromList([
  0, // ISO-8859-1
  ...latin1.encode(desc),
  0,
  ...latin1.encode(value),
]);

Uint8List _commPayload(String desc, String value) => Uint8List.fromList([
  0, // ISO-8859-1
  ...latin1.encode('eng'),
  ...latin1.encode(desc),
  0,
  ...latin1.encode(value),
]);

const String _smpb =
    ' 00000000 00000840 000001F4 0000000000001234 00000000 00000000';

const GaplessInfo _smpbInfo = GaplessInfo(
  delaySamples: 0x840, // 2112
  paddingSamples: 0x1F4, // 500
  sampleRate: 44100,
);

Future<PlayerController> _armedController() async {
  final c = await _testController();
  c.playlist.addAll([
    _track('a', 'Alpha'),
    _track('b', 'Beta'),
    _track('c', 'Gamma'),
  ]);
  await c.playIndex(0);
  c.debugArmPendingNextForTest();
  expect(c.hasPendingGapless, isTrue);
  return c;
}

void main() {
  setUp(() => Skin.applyTheme(AppTheme.original));
  tearDown(() => Skin.applyTheme(AppTheme.original));

  group('GaplessInfo and trim helpers', () {
    test('converts sample counts to durations and trims content', () {
      const info = GaplessInfo(
        delaySamples: 4410, // 100 ms at 44.1 kHz
        paddingSamples: 2205, // 50 ms
        sampleRate: 44100,
      );
      expect(info.isPlausible, isTrue);
      expect(info.hasTrims, isTrue);
      expect(info.delayDuration, const Duration(milliseconds: 100));
      expect(info.paddingDuration, const Duration(milliseconds: 50));

      const raw = Duration(seconds: 3);
      final trim = trimForLength(info, raw);
      expect(trim.trimStart, const Duration(milliseconds: 100));
      expect(trim.trimEnd, const Duration(milliseconds: 50));
      expect(trim.content, const Duration(milliseconds: 2850));
      expect(trim.hasTrims, isTrue);
      expect(info.contentDuration(raw), const Duration(milliseconds: 2850));
    });

    test('decoder-trimmed metadata is not trimmed again on playback', () {
      const raw = Duration(seconds: 3);
      const info = GaplessInfo(
        delaySamples: 4410,
        paddingSamples: 2205,
        sampleRate: 44100,
        decoderTrimmed: true,
      );
      // Duration estimation still describes the audible content window.
      expect(info.contentDuration(raw), const Duration(milliseconds: 2850));
      expect(trimForLength(info, raw).content, const Duration(milliseconds: 2850));
      // Playback must leave dr_mp3's already trimmed output alone.
      final playback = playbackTrimForLength(info, raw);
      expect(playback.trimStart, Duration.zero);
      expect(playback.trimEnd, Duration.zero);
      expect(playback.content, raw);
      expect(playback.hasTrims, isFalse);

      // iTunSMPB (not handled by dr_mp3) is still trimmed in playback.
      const itunes = GaplessInfo(
        delaySamples: 4410,
        paddingSamples: 2205,
        sampleRate: 44100,
      );
      final trimmed = playbackTrimForLength(itunes, raw);
      expect(trimmed.trimStart, const Duration(milliseconds: 100));
      expect(trimmed.trimEnd, const Duration(milliseconds: 50));
      expect(trimmed.content, const Duration(milliseconds: 2850));
      expect(playbackTrimForLength(null, raw).content, raw);
      expect(playbackTrimForLength(itunes, Duration.zero).content, Duration.zero);
    });

    test('missing or implausible metadata falls back to no trimming', () {
      const raw = Duration(seconds: 3);
      final none = trimForLength(null, raw);
      expect(none.trimStart, Duration.zero);
      expect(none.trimEnd, Duration.zero);
      expect(none.content, raw);
      expect(none.hasTrims, isFalse);

      const zero = GaplessInfo(
        delaySamples: 0,
        paddingSamples: 0,
        sampleRate: 44100,
      );
      expect(zero.isPlausible, isTrue);
      expect(zero.hasTrims, isFalse);
      expect(trimForLength(zero, raw).content, raw);

      const absurd = GaplessInfo(
        delaySamples: 44100 * 20,
        paddingSamples: 0,
        sampleRate: 44100,
      );
      expect(absurd.isPlausible, isFalse);
      expect(trimForLength(absurd, raw).content, raw);

      const negative = GaplessInfo(
        delaySamples: -1,
        paddingSamples: 0,
        sampleRate: 44100,
      );
      expect(negative.isPlausible, isFalse);

      const noRate = GaplessInfo(
        delaySamples: 100,
        paddingSamples: 100,
        sampleRate: 0,
      );
      expect(noRate.isPlausible, isFalse);

      // Trims longer than the stream are ignored rather than cutting it all.
      const longInfo = GaplessInfo(
        delaySamples: 44100 * 4,
        paddingSamples: 44100 * 4,
        sampleRate: 44100,
      );
      final tooLong = trimForLength(longInfo, const Duration(seconds: 5));
      expect(tooLong.content, const Duration(seconds: 5));
      expect(tooLong.hasTrims, isFalse);
      expect(trimForLength(longInfo, Duration.zero).content, Duration.zero);
    });

    test('JSON round-trips and rejects malformed payloads', () {
      const info = GaplessInfo(
        delaySamples: 576,
        paddingSamples: 1000,
        sampleRate: 44100,
      );
      expect(GaplessInfo.fromJson(info.toJson()), info);
      expect(info.hashCode, GaplessInfo.fromJson(info.toJson())!.hashCode);
      expect(info.toJson().containsKey('decoderTrimmed'), isFalse);
      const decoderInfo = GaplessInfo(
        delaySamples: 576,
        paddingSamples: 1000,
        sampleRate: 44100,
        decoderTrimmed: true,
      );
      expect(decoderInfo.toJson()['decoderTrimmed'], isTrue);
      expect(GaplessInfo.fromJson(decoderInfo.toJson()), decoderInfo);
      expect(decoderInfo == info, isFalse);
      expect(GaplessInfo.fromJson(null), isNull);
      expect(GaplessInfo.fromJson('nope'), isNull);
      expect(
        GaplessInfo.fromJson({
          'delaySamples': '576',
          'paddingSamples': 1000,
          'sampleRate': 44100,
        }),
        isNull,
      );
      expect(
        GaplessInfo.fromJson({
          'delaySamples': 44100 * 20,
          'paddingSamples': 0,
          'sampleRate': 44100,
        }),
        isNull,
      );
    });

    test('Track persists gapless info and applyMetadata keeps it', () {
      const info = GaplessInfo(
        delaySamples: 576,
        paddingSamples: 1000,
        sampleRate: 44100,
      );
      final t = _track('g', 'Gapless')..gapless = info;
      final json = t.toJson();
      expect(json['gapless'], info.toJson());
      expect(Track.fromJson(json).gapless, info);
      expect(_track('n', 'Plain').toJson().containsKey('gapless'), isFalse);
      expect(Track.fromJson(_track('n', 'Plain').toJson()).gapless, isNull);

      final copied = _track('m', 'Meta');
      copied.applyMetadata(const TrackMetadata(title: 'Meta', gapless: info));
      expect(copied.gapless, info);
      copied.applyMetadata(const TrackMetadata(title: 'Updated'));
      expect(copied.gapless, info);
    });

    test('position and scheduling helpers use content-window math', () {
      expect(playbackPositionOffset(trimStart: Duration.zero), Duration.zero);
      expect(
        playbackPositionOffset(
          trimStart: const Duration(milliseconds: 10),
          scheduledWait: const Duration(seconds: 2),
        ),
        const Duration(milliseconds: 2010),
      );

      const content = Duration(seconds: 10);
      expect(
        positionFromRaw(Duration.zero, Duration.zero, content),
        Duration.zero,
      );
      expect(
        positionFromRaw(
          const Duration(milliseconds: 500),
          const Duration(milliseconds: 100),
          content,
        ),
        const Duration(milliseconds: 400),
      );
      expect(
        positionFromRaw(
          const Duration(milliseconds: 50),
          const Duration(milliseconds: 100),
          content,
        ),
        Duration.zero,
      );
      expect(
        positionFromRaw(
          const Duration(seconds: 30),
          const Duration(seconds: 1),
          content,
        ),
        content,
      );

      const now = Duration(seconds: 5);
      expect(
        scheduledBoundary(
          engineNow: now,
          elapsed: const Duration(seconds: 4),
          contentDuration: content,
        ),
        const Duration(seconds: 11),
      );
      // Within minLead (60 ms default) or already ended: do not schedule.
      expect(
        scheduledBoundary(
          engineNow: now,
          elapsed: const Duration(milliseconds: 9950),
          contentDuration: content,
        ),
        isNull,
      );
      expect(
        scheduledBoundary(
          engineNow: now,
          elapsed: const Duration(milliseconds: 9940),
          contentDuration: content,
        ),
        const Duration(milliseconds: 5060),
      );
      expect(
        scheduledBoundary(
          engineNow: now,
          elapsed: const Duration(seconds: 11),
          contentDuration: content,
        ),
        isNull,
      );
      expect(
        scheduledBoundary(
          engineNow: now,
          elapsed: Duration.zero,
          contentDuration: Duration.zero,
        ),
        isNull,
      );
    });
  });

  group('MP3 gapless metadata parsing', () {
    test('parses LAME delay/padding from Xing and Info frames', () {
      const expected = GaplessInfo(
        delaySamples: 576,
        paddingSamples: 1024,
        sampleRate: 44100,
        decoderTrimmed: true,
      );
      for (final tag in ['Xing', 'Info']) {
        final frame = _mp3Frame(
          xingTag: tag,
          lame: 'LAME3.100',
          delay: 576,
          padding: 1024,
        );
        expect(parseMp3Gapless(frame), expected, reason: tag);
      }
      // Also works with 12-bit fields above 255 bytes.
      final wide = _mp3Frame(
        xingTag: 'Info',
        lame: 'Lavf58.76',
        delay: 3000,
        padding: 2500,
      );
      expect(
        parseMp3Gapless(wide),
        const GaplessInfo(
          delaySamples: 3000,
          paddingSamples: 2500,
          sampleRate: 44100,
          decoderTrimmed: true,
        ),
      );
    });

    test('ignores missing, truncated or bogus LAME tags', () {
      expect(parseMp3Gapless(Uint8List(0)), isNull);
      expect(parseMp3Gapless(_mp3Frame()), isNull);
      // Xing header without a printable encoder tag.
      expect(parseMp3Gapless(_mp3Frame(xingTag: 'Xing')), isNull);
      // Truncated before the LAME delay/padding bytes.
      final complete = _mp3Frame(
        xingTag: 'Xing',
        lame: 'LAME3.100',
        delay: 36,
        padding: 160,
      );
      expect(
        parseMp3Gapless(Uint8List.sublistView(complete, 0, 60)),
        isNull,
      );
      // Not an MPEG Layer III frame.
      expect(parseMp3Gapless(Uint8List.fromList([0, 1, 2, 3, 4, 5])), isNull);
    });

    test('parses iTunSMPB text values', () {
      expect(
        parseITunesSmpbText(_smpb, sampleRate: 44100),
        _smpbInfo,
      );
      expect(
        parseITunesSmpbText(
          '00000000 00000000 00000000 00000000',
          sampleRate: 44100,
        ),
        const GaplessInfo(
          delaySamples: 0,
          paddingSamples: 0,
          sampleRate: 44100,
        ),
      );
      expect(parseITunesSmpbText('', sampleRate: 44100), isNull);
      expect(parseITunesSmpbText('  ', sampleRate: 44100), isNull);
      expect(parseITunesSmpbText('00000000 1 2', sampleRate: 44100), isNull);
      expect(
        parseITunesSmpbText('zzzz 00000001 00000002 00000003', sampleRate: 44100),
        isNull,
      );
      // More than 10 seconds of delay is rejected as implausible.
      expect(
        parseITunesSmpbText(
          '00000000 00100000 00000000 00000000',
          sampleRate: 44100,
        ),
        isNull,
      );
      expect(parseITunesSmpbText(_smpb, sampleRate: 0), isNull);
    });

    test('parses iTunSMPB from ID3v2 TXXX and COMM frames', () {
      final txxxV4 = _id3Tag([
        _id3Frame('TXXX', _txxxPayload('iTunSMPB', _smpb)),
      ]);
      expect(
        parseId3v2ITunesGapless(txxxV4, sampleRate: 44100),
        _smpbInfo,
      );

      final commV3 = _id3Tag(
        [_id3Frame('COMM', _commPayload('iTunSMPB', _smpb), version: 3)],
        version: 3,
      );
      expect(parseId3v2ITunesGapless(commV3, sampleRate: 44100), _smpbInfo);

      final txxV22 = _id3Tag(
        [_id3Frame('TXX', _txxxPayload('iTunSMPB', _smpb), version: 2)],
        version: 2,
      );
      expect(parseId3v2ITunesGapless(txxV22, sampleRate: 44100), _smpbInfo);

      // The description need not be exact when the value looks like iTunSMPB.
      final altDesc = _id3Tag([
        _id3Frame('TXXX', _txxxPayload('iTunSMPB custom', _smpb)),
      ]);
      expect(
        parseId3v2ITunesGapless(altDesc, sampleRate: 44100),
        _smpbInfo,
      );

      // Unrelated TXXX frames are ignored.
      final other = _id3Tag([
        _id3Frame('TXXX', _txxxPayload('REPLAYGAIN_TRACK_GAIN', '-6.00 dB')),
      ]);
      expect(parseId3v2ITunesGapless(other, sampleRate: 44100), isNull);
    });

    test('rejects malformed ID3v2 tags', () {
      final valid = _id3Tag([
        _id3Frame('TXXX', _txxxPayload('iTunSMPB', _smpb)),
      ]);
      expect(
        parseId3v2ITunesGapless(
          Uint8List.sublistView(valid, 0, 15),
          sampleRate: 44100,
        ),
        isNull,
      );
      final badVersion = Uint8List.fromList(valid)..[3] = 9;
      expect(
        parseId3v2ITunesGapless(badVersion, sampleRate: 44100),
        isNull,
      );
      expect(
        parseId3v2ITunesGapless(valid, sampleRate: 0),
        isNull,
      );
      expect(
        parseId3v2ITunesGapless(
          Uint8List.fromList(latin1.encode('not an id3 tag')),
          sampleRate: 44100,
        ),
        isNull,
      );
    });

    test('prefers LAME frame metadata over ID3 iTunSMPB', () {
      final tag = _id3Tag([
        _id3Frame('TXXX', _txxxPayload('iTunSMPB', _smpb)),
      ]);
      final frame = _mp3Frame(
        xingTag: 'Xing',
        lame: 'LAME3.100',
        delay: 576,
        padding: 1024,
      );
      final both = Uint8List.fromList([...tag, ...frame]);
      expect(
        parseMp3Gapless(both),
        const GaplessInfo(
          delaySamples: 576,
          paddingSamples: 1024,
          sampleRate: 44100,
          decoderTrimmed: true,
        ),
      );

      // Without a LAME tag it falls back to the ID3v2 iTunSMPB value.
      final plainFrame = _mp3Frame();
      final fallback = Uint8List.fromList([...tag, ...plainFrame]);
      expect(parseMp3Gapless(fallback), _smpbInfo);
    });

    test('probeTrackMetadata stores gapless info and trims duration', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_gapless_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/xing.mp3');
      await file.writeAsBytes(
        _mp3Frame(
          xingTag: 'Xing',
          frames: 1000,
          lame: 'LAME3.100',
          delay: 36,
          padding: 160,
        ),
      );

      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      const info = GaplessInfo(
        delaySamples: 36,
        paddingSamples: 160,
        sampleRate: 44100,
        decoderTrimmed: true,
      );
      expect(meta!.gapless, info);
      expect(meta.sampleRate, 44100);
      expect(meta.channels, 2);
      expect(meta.bitrate, 128);
      final rawMs = (1000 * 1152 / 44100 * 1000).round();
      final raw = Duration(milliseconds: rawMs);
      final expected = info.contentDuration(raw);
      expect(expected, lessThan(raw));
      expect(meta.duration, expected);
    });
  });

  group('Gapless controller behavior (bindAudio: false)', () {
    test('defaults to enabled and persists the toggle', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      expect(c.gapless, isTrue);

      c.toggleGapless();
      expect(c.gapless, isFalse);
      expect(prefs.getBool('gapless'), isFalse);

      final reopened = PlayerController(prefs, bindAudio: false);
      addTearDown(reopened.dispose);
      expect(reopened.gapless, isFalse);
      reopened.toggleGapless();
      expect(reopened.gapless, isTrue);
      expect(prefs.getBool('gapless'), isTrue);

      final again = PlayerController(prefs, bindAudio: false);
      addTearDown(again.dispose);
      expect(again.gapless, isTrue);
    });

    test('restores a persisted disabled setting', () async {
      SharedPreferences.setMockInitialValues({'gapless': false});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      addTearDown(c.dispose);
      expect(c.gapless, isFalse);
    });

    test('plans the next gapless index respecting repeat, shuffle and flags',
        () async {
      final c = await _testController();
      addTearDown(c.dispose);
      expect(c.planGaplessNextIndex(), isNull);
      c.playlist.addAll([
        _track('a', 'Alpha'),
        _track('b', 'Beta'),
        _track('c', 'Gamma'),
      ]);
      expect(c.planGaplessNextIndex(), isNull); // not playing yet

      await c.playIndex(0);
      expect(c.planGaplessNextIndex(), 1);

      // Last track with repeat off: nothing to preload.
      await c.playIndex(2);
      expect(c.planGaplessNextIndex(), isNull);

      // Repeat all wraps around to the first track.
      c.cycleRepeat(); // all
      expect(c.repeat, LoopMode.all);
      expect(c.planGaplessNextIndex(), 0);

      // Repeat one uses the normal restart path.
      c.cycleRepeat(); // one
      expect(c.repeat, LoopMode.one);
      expect(c.planGaplessNextIndex(), isNull);

      c.cycleRepeat(); // off
      expect(c.repeat, LoopMode.off);
      await c.playIndex(0);
      expect(c.planGaplessNextIndex(), 1);

      // Shuffle picks something other than the current track.
      c.toggleShuffle();
      final shuffled = c.planGaplessNextIndex();
      expect(shuffled, isNotNull);
      expect(shuffled, isNot(0));
      c.toggleShuffle();

      // Stop after current suppresses preloading.
      c.toggleStopAfterCurrent();
      expect(c.planGaplessNextIndex(), isNull);
      c.toggleStopAfterCurrent();
      expect(c.planGaplessNextIndex(), 1);

      // Toggling gapless off suppresses preloading.
      c.toggleGapless();
      expect(c.gapless, isFalse);
      expect(c.planGaplessNextIndex(), isNull);
      c.toggleGapless();
      expect(c.planGaplessNextIndex(), 1);

      // Paused and stopped states do not preload.
      await c.pause();
      expect(c.planGaplessNextIndex(), isNull);
      await c.playOrResume();
      expect(c.planGaplessNextIndex(), 1);
      await c.stop();
      expect(c.planGaplessNextIndex(), isNull);
    });

    test('single-track repeat-all wrap does not schedule itself', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.playlist.add(_track('only', 'Only'));
      c.cycleRepeat(); // all
      await c.playIndex(0);
      expect(c.planGaplessNextIndex(), isNull);
    });

    test('pause, seek and stop cancel a pending preload', () async {
      final c = await _armedController();
      addTearDown(c.dispose);
      await c.pause();
      expect(c.hasPendingGapless, isFalse);

      final c2 = await _armedController();
      addTearDown(c2.dispose);
      await c2.seek(const Duration(seconds: 5));
      expect(c2.hasPendingGapless, isFalse);
      expect(c2.position, const Duration(seconds: 5));

      final c3 = await _armedController();
      addTearDown(c3.dispose);
      await c3.stop();
      expect(c3.hasPendingGapless, isFalse);
      expect(c3.playing, isFalse);
      expect(c3.hasSource, isFalse);
    });

    test('stop-after-current, fade and gapless-off cancel pending preload',
        () async {
      final c = await _armedController();
      addTearDown(c.dispose);
      c.toggleStopAfterCurrent();
      expect(c.hasPendingGapless, isFalse);

      final c2 = await _armedController();
      addTearDown(c2.dispose);
      c2.toggleGapless();
      expect(c2.gapless, isFalse);
      expect(c2.hasPendingGapless, isFalse);

      final c3 = await _armedController();
      addTearDown(c3.dispose);
      await c3.stopWithFade();
      expect(c3.fadingOut, isTrue);
      expect(c3.hasPendingGapless, isFalse);
      await c3.stop(); // cancel the fade timer before the test ends.
      expect(c3.fadingOut, isFalse);
    });

    test('manual next, previous and playIndex cancel pending preload',
        () async {
      final c = await _armedController();
      addTearDown(c.dispose);
      await c.next();
      expect(c.hasPendingGapless, isFalse);
      expect(c.currentIndex, 1);

      final c2 = await _armedController();
      addTearDown(c2.dispose);
      await c2.previous();
      expect(c2.hasPendingGapless, isFalse);
      expect(c2.currentIndex, 2);

      final c3 = await _armedController();
      addTearDown(c3.dispose);
      await c3.playIndex(2);
      expect(c3.hasPendingGapless, isFalse);
      expect(c3.currentIndex, 2);
    });

    test('playlist edits cancel and re-evaluate pending preload', () async {
      Future<void> check(void Function(PlayerController c) edit) async {
        final c = await _armedController();
        addTearDown(c.dispose);
        edit(c);
        expect(c.hasPendingGapless, isFalse);
      }

      await check((c) => c.reorder(1, 2));
      await check((c) {
        c.selectOnly(1);
        c.removeSelected();
      });
      await check((c) {
        c.selectOnly(1);
        c.moveSelection(-1);
      });
      await check((c) => c.sortBy('title'));
      await check((c) => c.shufflePlaylist());
      await check((c) => c.reversePlaylist());
      await check((c) => c.clearPlaylist());
      await check((c) => c.cropToSelected()); // selection is the current track
      await check(
        (c) => c.addEntries([
          const PlaylistEntry(
            path: '/music/added.mp3',
            title: 'Added',
            duration: Duration(seconds: 30),
          ),
        ]),
      );
      await check(
        (c) => c.addEntryToPlaylist(
          path: '/music/added2.mp3',
          title: 'Added 2',
          artist: 'Artist',
        ),
      );
    });

    test('removeMissingFiles cancels pending preload', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.playlist.addAll([
        Track(
          id: 'asset',
          title: 'Demo',
          artist: 'amplayer',
          path: 'assets/demo_retro.wav',
          isAsset: true,
          duration: const Duration(seconds: 12),
        ),
        _track('gone1', 'Gone One'),
        _track('gone2', 'Gone Two'),
      ]);
      await c.playIndex(0);
      c.debugArmPendingNextForTest();
      expect(c.hasPendingGapless, isTrue);

      expect(c.removeMissingFiles(), 2);
      expect(c.hasPendingGapless, isFalse);
      expect(c.currentIndex, 0);
      expect(c.currentTrack!.id, 'asset');
    });

    test('normal completion falls back cleanly and advances to next track',
        () async {
      final c = await _armedController();
      addTearDown(c.dispose);
      await c.handleTrackCompleteForTest();
      expect(c.currentIndex, 1);
      expect(c.currentTrack!.id, 'b');
      expect(c.playing, isTrue);
      expect(c.hasPendingGapless, isFalse);
    });

    test('ReplayGain gain follows the gapless hand-off target', () async {
      final c = await _testController();
      addTearDown(c.dispose);
      c.setVolume(0.8);
      c.setReplayGainMode(ReplayGainMode.track);
      c.playlist.addAll([
        Track(
          id: 'a',
          title: 'Alpha',
          artist: 'Artist',
          path: '/music/a.mp3',
          duration: const Duration(minutes: 4),
          replayGainTrackDb: -6,
        ),
        Track(
          id: 'b',
          title: 'Beta',
          artist: 'Artist',
          path: '/music/b.mp3',
          duration: const Duration(minutes: 4),
          replayGainTrackDb: -12,
        ),
      ]);
      await c.playIndex(0);
      c.debugArmPendingNextForTest();
      expect(c.engineGain, closeTo(0.8 * 0.501187, 1e-5));

      await c.handleTrackCompleteForTest();
      expect(c.currentTrack!.id, 'b');
      expect(c.engineGain, closeTo(0.8 * 0.2511886, 1e-5));
      expect(c.volume, closeTo(0.8, 1e-9));
    });

    test('completion still honors stopAfterCurrent and repeat one', () async {
      final c = await _armedController();
      addTearDown(c.dispose);
      c.toggleStopAfterCurrent();
      expect(c.hasPendingGapless, isFalse);
      await c.handleTrackCompleteForTest();
      expect(c.playing, isFalse);
      expect(c.stopAfterCurrent, isFalse);
      expect(c.currentIndex, 0);

      final c2 = await _armedController();
      addTearDown(c2.dispose);
      // Simulate repeat-one becoming active after arming (cycleRepeat itself
      // refreshes and cancels pending preloads).
      c2.repeat = LoopMode.one;
      await c2.handleTrackCompleteForTest();
      expect(c2.hasPendingGapless, isFalse);
      expect(c2.currentIndex, 0);
      expect(c2.playing, isTrue);
    });
  });

  testWidgets('main menu exposes Gapless playback toggle', (tester) async {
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
    await tester.tap(find.byTooltip('Main menu').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Gapless playback'), findsOneWidget);

    await tester.ensureVisible(find.text('Gapless playback'));
    await tester.pump();
    await tester.tap(find.text('Gapless playback'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.gapless, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('gapless'), isFalse);
  });
}

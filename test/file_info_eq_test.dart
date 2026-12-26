import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/models/track.dart';
import 'package:amplayer/state/player_controller.dart';
import 'package:amplayer/utils/eqf.dart';
import 'package:amplayer/utils/file_info.dart';
import 'package:amplayer/utils/metadata.dart';
import 'package:amplayer/widgets/equalizer_window.dart';

Future<PlayerController> _testController() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return PlayerController(prefs, bindAudio: false);
}

Future<File> _writeWav(
  Directory dir, {
  required int bits,
  required int channels,
  required int sampleRate,
}) async {
  const frames = 100;
  final dataSize = frames * channels * (bits ~/ 8);
  final bytes = BytesBuilder();
  final header = ByteData(44)
    ..setUint32(0, 0x46464952, Endian.little) // RIFF
    ..setUint32(4, 36 + dataSize, Endian.little)
    ..setUint32(8, 0x45564157, Endian.little) // WAVE
    ..setUint32(12, 0x20746D66, Endian.little) // 'fmt '
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, channels, Endian.little)
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * channels * (bits ~/ 8), Endian.little)
    ..setUint16(32, channels * (bits ~/ 8), Endian.little)
    ..setUint16(34, bits, Endian.little)
    ..setUint32(36, 0x61746164, Endian.little) // 'data'
    ..setUint32(40, dataSize, Endian.little);
  bytes.add(header.buffer.asUint8List());
  bytes.add(Uint8List(dataSize));
  final file = File('${dir.path}/tone_$bits.wav');
  await file.writeAsBytes(bytes.toBytes());
  return file;
}

Uint8List _buildFlac({
  required int sampleRate,
  required int channels,
  required int bits,
}) {
  final body = ByteData(34);
  final packed =
      (BigInt.from(sampleRate) << 44) |
      (BigInt.from(channels - 1) << 41) |
      (BigInt.from(bits - 1) << 36);
  body.setUint64(10, packed.toInt(), Endian.big);
  final out = BytesBuilder()
    ..add(ascii.encode('fLaC'))
    ..add(Uint8List.fromList([0x00, 0x00, 0x00, 0x22]))
    ..add(body.buffer.asUint8List());
  return out.toBytes();
}

void main() {
  test('file info formatting helpers', () {
    expect(fmtFileFormat('/music/Artist - Song.MP3'), 'MP3');
    expect(fmtFileFormat(r'C:\music\song.flac'), 'FLAC');
    expect(fmtFileFormat('assets/demo_retro.wav'), 'WAV');
    expect(fmtFileFormat('song.WAVE'), 'WAV');
    expect(fmtFileFormat('song.m4a'), 'M4A');
    expect(fmtFileFormat('song.ogg'), 'OGG');
    expect(fmtFileFormat('song.oga'), 'OGG');
    expect(fmtFileFormat('song.aif'), 'AIFF');
    expect(fmtFileFormat('song'), '—');

    expect(fmtFileSize(0), '0 B');
    expect(fmtFileSize(512), '512 B');
    expect(fmtFileSize(1024), '1 KB');
    expect(fmtFileSize(1536), '1.5 KB');
    expect(fmtFileSize(1048576), '1 MB');
    expect(fmtFileSize(5 * 1024 * 1024 + 512 * 1024), '5.5 MB');

    expect(fmtSampleRate(44100), '44.1 kHz');
    expect(fmtSampleRate(48000), '48 kHz');
    expect(fmtSampleRate(22050), '22.05 kHz');
    expect(fmtSampleRate(null), '—');

    expect(fmtChannels(1), 'Mono');
    expect(fmtChannels(2), 'Stereo');
    expect(fmtChannels(6), '6 channels');
    expect(fmtChannels(null), '—');

    expect(fmtBitDepth(16), '16-bit');
    expect(fmtBitDepth(null), '—');
    expect(fmtBitrate(320), '320 kbps');
    expect(fmtBitrate(null), '—');
  });

  test('Track JSON round-trips bit depth', () {
    final demo = Track.demo();
    expect(demo.bitDepth, 16);
    expect(Track.fromJson(demo.toJson()).bitDepth, 16);

    final t = Track(
      id: 'x',
      title: 'Song',
      artist: 'Artist',
      path: '/music/song.flac',
      bitDepth: 24,
    );
    expect(Track.fromJson(t.toJson()).bitDepth, 24);
  });

  test('probeTrackMetadata reads WAV PCM bit depth', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_wav_bits_');
    addTearDown(() => dir.delete(recursive: true));

    final f16 = await _writeWav(dir, bits: 16, channels: 2, sampleRate: 44100);
    final m16 = await probeTrackMetadata(f16.path);
    expect(m16, isNotNull);
    expect(m16!.bitDepth, 16);
    expect(m16.channels, 2);

    final f24 = await _writeWav(dir, bits: 24, channels: 1, sampleRate: 48000);
    final m24 = await probeTrackMetadata(f24.path);
    expect(m24, isNotNull);
    expect(m24!.bitDepth, 24);
    expect(m24.channels, 1);
  });

  test('probeTrackMetadata reads FLAC STREAMINFO bit depth', () async {
    final dir = await Directory.systemTemp.createTemp('amplayer_flac_bits_');
    addTearDown(() => dir.delete(recursive: true));

    for (final bits in [16, 24]) {
      final file = File('${dir.path}/tone_$bits.flac');
      await file.writeAsBytes(
        _buildFlac(sampleRate: 44100, channels: 2, bits: bits),
      );
      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.bitDepth, bits);
      expect(meta.channels, 2);
    }
  });

  test('eqf values map onto Winamp slider values', () {
    expect(eqfByteToDb(31), 0.0);
    expect(eqfByteToDb(0), 12.0);
    expect(eqfByteToDb(62), -12.0);
    expect(eqfByteToDb(63), -12.0);
    expect(eqfDbToByte(0), 31);
    expect(eqfDbToByte(12), 0);
    expect(eqfDbToByte(-12), 62);
    expect(eqfDbToByte(20), 0);
    expect(eqfDbToByte(-20), 63);
    expect(eqfDbToByte(double.nan), 31);
    for (var b = 0; b <= 62; b++) {
      expect(eqfDbToByte(eqfByteToDb(b)), b, reason: 'byte $b');
    }
  });

  test('eqf build and parse match Winamp layout and round-trip', () {
    const rockValues = [45, 40, 23, 19, 26, 39, 47, 50, 50, 50];
    final rock = EqfPreset('Rock', [
      for (final v in rockValues) eqfValueToDb(v),
    ], eqfValueToDb(33));
    const flat = EqfPreset('Flat', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 0);
    final bytes = buildEqf([rock, flat]);
    expect(bytes.length, 31 + 2 * 268);
    expect(
      latin1.decode(bytes.sublist(0, 31)),
      'Winamp EQ library file v1.1\x1a!--',
    );
    // Rock's 60 Hz band is 45, stored as 64 - 45 = 19.
    expect(bytes[31 + 257], 19);
    // Flat preamp is 0 dB, stored as 64 - 33 = 31.
    expect(bytes[31 + 257 + 10], 31);

    final parsed = parseEqf(bytes);
    expect(parsed.length, 2);
    expect(parsed[0].name, 'Rock');
    expect(parsed[0].preamp, closeTo(0.0, 1e-9));
    for (var i = 0; i < 10; i++) {
      expect(parsed[0].bands[i], closeTo(eqfValueToDb(rockValues[i]), 1e-9));
    }
    expect(parsed[1].name, 'Flat');
    expect(parsed[1].bands.every((b) => b == 0.0), isTrue);
  });

  test('eqf parser handles names, bad headers and partial entries', () {
    final bytes = buildEqf([
      const EqfPreset('Ünïcode', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 0),
    ]);
    expect(parseEqf(bytes).single.name, 'Ünïcode');

    // A lone 0xE9 is Latin-1, not UTF-8.
    final latin = Uint8List.fromList(bytes);
    latin[31] = 0xE9;
    latin[32] = 0;
    expect(parseEqf(latin).single.name, 'é');

    expect(() => parseEqf(ascii.encode('hello')), throwsFormatException);
    expect(() => parseEqf(Uint8List(0)), throwsFormatException);
    expect(parseEqf(buildEqf(const [])), isEmpty);

    final multi = buildEqf(const [
      EqfPreset('A', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 0),
      EqfPreset('B', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 0),
    ]);
    final truncated = multi.sublist(0, multi.length - 5);
    expect(parseEqf(truncated).length, 1);

    final long = 'é' * 200;
    final fitted = parseEqf(
      buildEqf([
        EqfPreset(long, const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 0),
      ]),
    ).single.name;
    expect(fitted.runes.length, 128);
    expect(long.startsWith(fitted), isTrue);
  });

  test('user EQ presets save, apply, delete and persist', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = PlayerController(prefs, bindAudio: false);
    c.setBand(0, 6.0);
    c.setPreamp(-3.0);
    expect(c.saveUserPreset('  My Preset  '), isTrue);
    expect(c.userPresets.length, 1);
    expect(c.userPresets.single.name, 'My Preset');
    expect(c.eqPresetName, 'My Preset');
    expect(c.saveUserPreset('   '), isFalse);

    final c2 = PlayerController(prefs, bindAudio: false);
    expect(c2.userPresets.length, 1);
    expect(c2.userPresets.single.name, 'My Preset');
    expect(c2.userPresets.single.bands[0], 6.0);
    expect(c2.userPresets.single.preamp, -3.0);

    c2.setBand(0, -5.0);
    c2.setPreamp(4.0);
    expect(c2.eqPresetName, 'Custom');
    c2.applyUserPreset('My Preset');
    expect(c2.eqPresetName, 'My Preset');
    expect(c2.eqBands[0], 6.0);
    expect(c2.preamp, -3.0);

    // Saving the same name replaces the existing user preset.
    c2.setBand(1, 2.0);
    c2.saveUserPreset('My Preset');
    expect(c2.userPresets.length, 1);
    expect(c2.userPresets.single.bands[1], 2.0);

    c2.deleteUserPreset('My Preset');
    expect(c2.userPresets, isEmpty);
    expect(c2.eqPresetName, 'Custom');
    final c3 = PlayerController(prefs, bindAudio: false);
    expect(c3.userPresets, isEmpty);
  });

  test('applyEqfPreset updates sliders state and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = PlayerController(prefs, bindAudio: false);
    final bands = [1.0, -1.0, 2.0, -2.0, 3.0, -3.0, 4.0, -4.0, 5.0, -5.0];
    c.applyEqfPreset(EqfPreset('Imported', bands, -2.0));
    expect(c.eqPresetName, 'Imported');
    expect(c.eqBands, bands);
    expect(c.preamp, -2.0);

    final c2 = PlayerController(prefs, bindAudio: false);
    expect(c2.eqPresetName, 'Imported');
    expect(c2.eqBands, bands);
    expect(c2.preamp, -2.0);
  });

  testWidgets('Alt+3 and main menu open the File info dialog', (tester) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(AmplayerApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);

    expect(find.text('FILE INFO'), findsOneWidget);
    expect(find.text('Retro Synth Demo'), findsOneWidget);
    expect(find.text('amplayer Demos'), findsOneWidget);
    expect(find.text('Synthwave'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('WAV'), findsOneWidget);
    expect(find.text('352 kbps'), findsOneWidget);
    expect(find.text('22.05 kHz'), findsOneWidget);
    expect(find.text('Mono'), findsOneWidget);
    expect(find.text('16-bit'), findsOneWidget);
    expect(find.text('0:12'), findsWidgets);
    expect(find.text('assets/demo_retro.wav'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('FILE INFO'), findsNothing);

    await tester.tap(find.byTooltip('Main menu').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('File info...'), findsOneWidget);
    await tester.tap(find.text('File info...'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('FILE INFO'), findsOneWidget);
  });

  testWidgets('Equalizer preset menu saves, applies and deletes user presets', (
    tester,
  ) async {
    final c = await _testController();
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => EqualizerWindow(c: c),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('PRESETS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Save preset...'), findsOneWidget);
    expect(find.text('Import .eqf...'), findsOneWidget);
    expect(find.text('Export .eqf...'), findsOneWidget);

    await tester.tap(find.text('Save preset...'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('SAVE PRESET'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'My EQ');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.userPresets.single.name, 'My EQ');
    expect(c.eqPresetName, 'My EQ');

    c.applyPreset('Rock');
    await tester.pump();
    await tester.tap(find.text('PRESETS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('My EQ'), findsOneWidget);
    await tester.ensureVisible(find.text('My EQ'));
    await tester.pump();
    await tester.tap(find.text('My EQ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.eqPresetName, 'My EQ');

    await tester.tap(find.text('PRESETS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Delete preset...'));
    await tester.pump();
    await tester.tap(find.text('Delete preset...'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('DELETE PRESET'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(c.userPresets, isEmpty);
    await tester.tap(find.text('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('DELETE PRESET'), findsNothing);
  });
}

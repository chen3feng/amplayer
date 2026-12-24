import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:amplayer/models/track.dart';
import 'package:amplayer/utils/metadata.dart';
import 'package:amplayer/utils/text_encoding.dart';
import 'package:chinese_codec/chinese_codec.dart';
import 'package:flutter_test/flutter_test.dart';

/// Latin-1 view of [bytes] — what the old Latin-1-only path produced.
String _mojibake(List<int> bytes) => latin1.decode(bytes);

void main() {
  group('repairLegacyText', () {
    test('decodes GBK text misread as Latin-1', () {
      expect(repairLegacyText(_mojibake(gbk.encode('宁夏'))), '宁夏');
      expect(repairLegacyText(_mojibake(gbk.encode('梁静茹'))), '梁静茹');
      expect(repairLegacyText(_mojibake(gbk.encode('梵唱大悲咒'))), '梵唱大悲咒');
      expect(repairLegacyText(_mojibake(gbk.encode('我们是共产主义接班人'))),
          '我们是共产主义接班人');
      expect(repairLegacyText(_mojibake(gbk.encode('One Night In 北京'))),
          'One Night In 北京');
      expect(repairLegacyText(_mojibake(gbk.encode('QQ爱'))), 'QQ爱');
    });

    test('decodes Big5 text misread as Latin-1', () {
      for (final word in [
        '周杰倫',
        '五月天',
        '蔡依林',
        '張學友',
        '告白氣球',
        '晴天',
        '稻香',
        '臺灣',
        '愛你一萬年',
        '海闊天空',
        '光輝歲月',
        '龍捲風',
        '雙截棍',
        '周杰倫 - 告白氣球',
        '五月天 - 突然好想你',
        '陳奕迅 - 十年',
        '鄧麗君 - 月亮代表我的心',
      ]) {
        final mojibake = _mojibake(big5.encode(word));
        expect(repairLegacyText(mojibake), word, reason: word);
      }
    });

    test('decodes UTF-8 text misread as Latin-1', () {
      for (final word in ['晴天', '你的名字', '陈奕迅', '周杰伦 - 稻香']) {
        final mojibake = _mojibake(utf8.encode(word));
        expect(repairLegacyText(mojibake), word, reason: word);
      }
    });

    test('leaves real Unicode and Latin-1 text untouched', () {
      for (final text in [
        '悄悄蒙上你的眼睛',
        'T-ara (티아라)',
        'Vitas永恒的吻',
        'Beyoncé',
        'Nebudem ztrácet cas',
        'Björk',
        'café',
        'Plain ASCII',
      ]) {
        expect(repairLegacyText(text), text, reason: text);
      }
    });
  });

  group('decodeLegacyBytes', () {
    test('decodes playlist files in UTF-8, GBK and Big5', () {
      const m3u = '#EXTM3U\n#EXTINF:200,周杰倫 - 晴天\n'
          'E:\\Music\\周杰倫 - 晴天.mp3\n';
      expect(decodeLegacyBytes(utf8.encode(m3u)), m3u);
      expect(decodeLegacyBytes(gbk.encode(m3u)), m3u);
      expect(decodeLegacyBytes(big5.encode(m3u)), m3u);
    });

    test('handles UTF-16 with BOM', () {
      final bytes = <int>[0xFF, 0xFE];
      for (final unit in '晴天'.codeUnits) {
        bytes
          ..add(unit & 0xFF)
          ..add(unit >> 8);
      }
      expect(decodeLegacyBytes(bytes), '晴天');
    });
  });

  group('Track', () {
    test('fromPath repairs legacy file names', () {
      final mojibake = _mojibake(gbk.encode('梁静茹 - 宁夏'));
      final track = Track.fromPath('C:\\Music\\$mojibake.mp3');
      expect(track.artist, '梁静茹');
      expect(track.title, '宁夏');
    });

    test('fromJson repairs persisted legacy tags', () {
      final track = Track.fromJson({
        'title': _mojibake(gbk.encode('宁夏')),
        'artist': _mojibake(gbk.encode('梁静茹')),
        'path': 'C:\\Music\\001.mp3',
        'album': _mojibake(gbk.encode('专辑')),
      });
      expect(track.title, '宁夏');
      expect(track.artist, '梁静茹');
      expect(track.album, '专辑');
    });
  });

  group('probeTrackMetadata', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('amplayer_tags_');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('decodes GBK ID3v1 tags', () async {
      final file = File('${tempDir.path}/id3v1.mp3');
      final tag = Uint8List(128);
      tag.setRange(0, 3, 'TAG'.codeUnits);
      final title = gbk.encode('宁夏');
      final artist = gbk.encode('梁静茹');
      final album = gbk.encode('专辑');
      tag.setRange(3, 3 + title.length, title);
      tag.setRange(33, 33 + artist.length, artist);
      tag.setRange(63, 63 + album.length, album);
      file.writeAsBytesSync([...List<int>.filled(512, 0xFF), ...tag]);

      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.title, '宁夏');
      expect(meta.artist, '梁静茹');
      expect(meta.album, '专辑');
    });

    test('decodes GBK and Big5 ID3v2 frames marked as Latin-1', () async {
      final file = File('${tempDir.path}/id3v2.mp3');
      final body = BytesBuilder();

      void addFrame(String id, List<int> textBytes) {
        final payload = <int>[0, ...textBytes];
        body.add(ascii.encode(id));
        body.add([0, 0, 0, payload.length]);
        body.add([0, 0]);
        body.add(payload);
      }

      addFrame('TIT2', gbk.encode('宁夏'));
      addFrame('TPE1', big5.encode('周杰倫'));
      addFrame('TALB', gbk.encode('专辑'));
      final frames = body.toBytes();
      final header = <int>[
        0x49, 0x44, 0x33, // ID3
        3, 0, // v2.3
        0, // flags
        (frames.length >> 21) & 0x7F,
        (frames.length >> 14) & 0x7F,
        (frames.length >> 7) & 0x7F,
        frames.length & 0x7F,
      ];
      file.writeAsBytesSync([...header, ...frames, ...List<int>.filled(512, 0xFF)]);

      final meta = await probeTrackMetadata(file.path);
      expect(meta, isNotNull);
      expect(meta!.title, '宁夏');
      expect(meta.artist, '周杰倫');
      expect(meta.album, '专辑');
    });
  });
}

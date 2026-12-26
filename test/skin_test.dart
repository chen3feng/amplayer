import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:amplayer/app.dart';
import 'package:amplayer/skin.dart';
import 'package:amplayer/skin_loader.dart';
import 'package:amplayer/state/player_controller.dart';

String _hex(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0')}';

List<int> _buildZip(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile.string(entry.key, entry.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

String _viscolor(List<String> lines) => lines.join('\n');

const String _pledit = '''
[Text]
Normal=#00FF00
Current=#FFFFFF
NormalBG=#102030
SelectedBG=#0000FF
[Fonts]
Text=Arial
''';

String _fullViscolor() =>
    _viscolor([for (var i = 0; i < 24; i++) '$i,${i + 1},${i + 2}']);

SkinTheme _oceanSkin() => parseSkinJson('''
{
  "schemaVersion": 1,
  "id": "ocean",
  "label": "Ocean",
  "base": "bento",
  "style": "classic",
  "tokens": {
    "green": "#00CCFF",
    "accent": "#3399FF",
    "spectrumColors": ["#000011", "#000022", "#000033", "#000044", "#000055"]
  }
}
''');

class _MemoryAssetBundle extends AssetBundle {
  final Map<String, String> assets;

  _MemoryAssetBundle(this.assets);

  @override
  Future<ByteData> load(String key) async {
    final value = assets[key];
    if (value == null) throw FlutterError('Missing asset $key');
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(value)));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final value = assets[key];
    if (value == null) throw FlutterError('Missing asset $key');
    return value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => Skin.applyTheme(AppTheme.original));

  group('JSON skin parsing', () {
    test('applies token overrides over the selected base theme', () {
      final theme = parseSkinJson('''
{
  "schemaVersion": 1,
  "id": "ocean",
  "label": "Ocean",
  "description": "Test skin",
  "author": "tester",
  "base": "bento",
  "style": "classic",
  "tokens": {
    "green": "#00CCFF",
    "greenGlow": "00DDFF",
    "spectrumColors": ["#000011", "#000022", "#000033", "#000044", "#000055"],
    "playlistText": "#112233"
  }
}
''', sourcePath: 'assets/skins/ocean.json');

      expect(theme.key, 'json:ocean');
      expect(theme.label, 'Ocean');
      expect(theme.isBuiltIn, isFalse);
      expect(theme.source, 'assets/skins/ocean.json');
      expect(theme.style, SkinStyle.classic);
      expect(theme.palette.label, 'Ocean');
      expect(theme.palette.green, const Color(0xFF00CCFF));
      expect(theme.palette.greenGlow, const Color(0xFF00DDFF));
      // Unspecified tokens come from the base theme.
      expect(theme.palette.accent, SkinPalette.bento.accent);
      expect(theme.palette.windowEdge, SkinPalette.bento.windowEdge);
      expect(theme.palette.spectrumColors, const [
        Color(0xFF000011),
        Color(0xFF000022),
        Color(0xFF000033),
        Color(0xFF000044),
        Color(0xFF000055),
      ]);
      expect(theme.palette.playlistText, const Color(0xFF112233));
    });

    test('defaults to the Original base and its style', () {
      final theme = parseSkinJson(
        '{"id": "minimal", "label": "Minimal", "tokens": {"red": "#AA0000"}}',
      );
      expect(theme.style, SkinStyle.classic);
      expect(theme.palette.red, const Color(0xFFAA0000));
      expect(theme.palette.blue, SkinPalette.original.blue);
    });

    test('supports a full palette with every token', () {
      final source = SkinPalette.original.toTokenMap();
      final encoded = <String, Object>{
        for (final entry in source.entries)
          entry.key: entry.value is Color
              ? _hex(entry.value as Color)
              : [for (final c in entry.value as List<Color>) _hex(c)],
      };
      final theme = parseSkinJson(
        jsonEncode({
          'schemaVersion': 1,
          'id': 'full',
          'label': 'Full',
          'tokens': encoded,
        }),
      );
      final parsed = theme.palette.toTokenMap();
      expect(parsed.keys.toSet(), source.keys.toSet());
      for (final key in source.keys) {
        expect(parsed[key], source[key], reason: key);
      }
    });

    test('parses #RRGGBB, RRGGBB and #AARRGGBB colours', () {
      expect(parseSkinColor('#112233'), const Color(0xFF112233));
      expect(parseSkinColor('112233'), const Color(0xFF112233));
      expect(parseSkinColor('#80112233'), const Color(0x80112233));
      expect(
        () => parseSkinColor('#12345'),
        throwsA(isA<SkinFormatException>()),
      );
      expect(() => parseSkinColor('red'), throwsA(isA<SkinFormatException>()));
    });

    test('rejects malformed and invalid skin documents', () {
      void invalid(String source) {
        expect(
          () => parseSkinJson(source),
          throwsA(isA<SkinFormatException>()),
          reason: source,
        );
      }

      invalid('not json');
      invalid('[]');
      invalid('{}');
      invalid('{"id": "x"}');
      invalid('{"label": "X"}');
      invalid('{"id": "Upper", "label": "X"}');
      invalid('{"id": "original", "label": "X"}');
      invalid('{"id": "x", "label": "  "}');
      invalid('{"id": "x", "label": "X", "base": "neon"}');
      invalid('{"id": "x", "label": "X", "style": "flat"}');
      invalid('{"id": "x", "label": "X", "schemaVersion": 2}');
      invalid('{"id": "x", "label": "X", "tokens": []}');
      invalid('{"id": "x", "label": "X", "tokens": {"nope": "#FFFFFF"}}');
      invalid('{"id": "x", "label": "X", "tokens": {"green": 123}}');
      invalid('{"id": "x", "label": "X", "tokens": {"green": "#GGGGGG"}}');
      invalid('{"id": "x", "label": "X", "tokens": {"appBg": "#000000"}}');
      invalid(
        '{"id": "x", "label": "X", "tokens": '
        '{"appBg": ["#000000", "#111111", "#222222", "#333333"]}}',
      );
      invalid('{"id": "x", "label": "X", "tokens": {"appBg": "#000000"}}');
      invalid('{"id": "x", "label": "X", "unknown": true}');
    });
  });

  group('bundled JSON skins', () {
    test('loads assets/skins/ember.json from the asset manifest', () async {
      final skins = await loadBundledSkins(rootBundle);
      final ember = skins.where((s) => s.key == 'json:ember').toList();
      expect(ember, hasLength(1));
      expect(ember.single.label, 'Ember');
      expect(ember.single.palette.accent, const Color(0xFFFF9A3C));
      expect(ember.single.palette.windowEdge, SkinPalette.original.windowEdge);
      expect(ember.single.palette.spectrumColors, hasLength(5));
    });

    test('skips invalid and duplicate assets without failing', () async {
      final bundle = _MemoryAssetBundle({
        'assets/skins/good.json':
            '{"id": "good", "label": "Good", "tokens": {"green": "#00FF00"}}',
        'assets/skins/bad.json': '{broken',
        'assets/skins/zdup.json':
            '{"id": "good", "label": "Dup", "tokens": {"green": "#FF0000"}}',
        'assets/skins/missing.json': '',
      });
      final skins = await loadBundledSkins(
        bundle,
        assetKeys: [
          'assets/skins/bad.json',
          'assets/skins/good.json',
          'assets/skins/zdup.json',
          'assets/skins/missing.json',
        ],
      );
      expect(skins.map((s) => s.key), ['json:good']);
      expect(skins.single.palette.green, const Color(0xFF00FF00));
    });

    test('returns an empty list when no skins are present', () async {
      final bundle = _MemoryAssetBundle({});
      expect(await loadBundledSkins(bundle, assetKeys: []), isEmpty);
    });
  });

  group('classic .wsz skins', () {
    test('maps pledit.txt and viscolor.txt onto the vector skin', () {
      final bytes = _buildZip({
        'PLEDIT.TXT': _pledit,
        'sub/VISCOLOR.TXT': _fullViscolor(),
      });
      final theme = parseWszSkin(bytes, path: '/skins/My Skin.wsz');
      expect(theme.key, 'wsz:/skins/My Skin.wsz');
      expect(theme.label, 'My Skin');
      expect(theme.source, '/skins/My Skin.wsz');
      expect(theme.style, SkinStyle.classic);

      final p = theme.palette;
      expect(p.playlistText, const Color(0xFF00FF00));
      expect(p.playlistCurrentText, const Color(0xFFFFFFFF));
      expect(p.playlistBg[0], const Color(0xFF102030));
      expect(p.playlistBg[1], isNot(const Color(0xFF102030)));
      expect(p.playlistCurrent[0], const Color(0xFF0000FF));
      expect(p.playlistSelected[0], isNot(const Color(0xFF0000FF)));
      expect(p.playlistTextDim, isNot(p.playlistText));

      // viscolor index 0 = background, 1 = grid/baseline, 2..17 spectrum
      // (top..bottom), 23 = peak. Our palette stores spectrum bottom..top.
      expect(p.spectrumBackground, const Color.fromARGB(255, 0, 1, 2));
      expect(p.spectrumBaseline, const Color.fromARGB(255, 1, 2, 3));
      expect(p.spectrumReflection.a, closeTo(0x33 / 255, 0.001));
      expect(p.spectrumColors, const [
        Color.fromARGB(255, 17, 18, 19),
        Color.fromARGB(255, 14, 15, 16),
        Color.fromARGB(255, 11, 12, 13),
        Color.fromARGB(255, 8, 9, 10),
        Color.fromARGB(255, 5, 6, 7),
      ]);
      expect(p.spectrumPeak, const Color.fromARGB(255, 23, 24, 25));

      // Tokens not present in the .wsz files stay Original.
      expect(p.green, SkinPalette.original.green);
      expect(p.windowEdge, SkinPalette.original.windowEdge);
      expect(p.textLight, SkinPalette.original.textLight);
    });

    test('works with only pledit.txt', () {
      final bytes = _buildZip({'pledit.txt': _pledit});
      final theme = parseWszSkin(bytes, path: '/skins/pl.wsz');
      expect(theme.palette.playlistText, const Color(0xFF00FF00));
      expect(theme.palette.spectrumColors, SkinPalette.original.spectrumColors);
      expect(theme.palette.spectrumBackground, const Color(0x00000000));
    });

    test('works with only viscolor.txt', () {
      final bytes = _buildZip({'viscolor.txt': _fullViscolor()});
      final theme = parseWszSkin(bytes, path: '/skins/vis.wsz');
      expect(
        theme.palette.spectrumBaseline,
        const Color.fromARGB(255, 1, 2, 3),
      );
      expect(theme.palette.playlistBg, SkinPalette.original.playlistBg);
      expect(theme.palette.playlistText, SkinPalette.original.playlistText);
    });

    test('handles Winamp colour quirks and invalid lines gracefully', () {
      final bytes = _buildZip({
        'pledit.txt': '''
[Text]
Normal=00ff00ff
Current=#FFFFFF ; current track
NormalBG=000000
SelectedBG=not-a-colour
''',
        'viscolor.txt': '''
; comment
oops
999,0,0
10, 20, 30
11,21,31
''',
      });
      final theme = parseWszSkin(bytes, path: '/skins/quirks.wsz');
      expect(theme.palette.playlistText, const Color(0xFF00FF00));
      expect(theme.palette.playlistCurrentText, const Color(0xFFFFFFFF));
      expect(
        theme.palette.playlistCurrent[0],
        SkinPalette.original.playlistCurrent[0],
      );
      // Invalid viscolor lines are skipped, so the first valid line is index 0.
      expect(
        theme.palette.spectrumBackground,
        const Color.fromARGB(255, 10, 20, 30),
      );
      expect(
        theme.palette.spectrumBaseline,
        const Color.fromARGB(255, 11, 21, 31),
      );
    });

    test('rejects malformed archives and bitmap-only skins', () {
      expect(
        () => parseWszSkin([1, 2, 3, 4, 5], path: '/skins/bad.wsz'),
        throwsA(
          isA<SkinFormatException>().having(
            (e) => e.message,
            'message',
            contains('Not a valid .wsz'),
          ),
        ),
      );
      final bitmapOnly = _buildZip({'main.bmp': 'not really a bitmap'});
      expect(
        () => parseWszSkin(bitmapOnly, path: '/skins/bitmap.wsz'),
        throwsA(
          isA<SkinFormatException>().having(
            (e) => e.message,
            'message',
            contains('no usable pledit.txt or viscolor.txt'),
          ),
        ),
      );
    });

    test('parseViscolorColors ignores out-of-range and non-numeric lines', () {
      expect(
        parseViscolorColors('0,0,0\n256,0,0\n-1,2,3\n1,2\nx,y,z\n1,2,3\n'),
        const [Color(0xFF000000), Color(0xFF010203)],
      );
    });
  });

  group('theme selection and persistence', () {
    test(
      'cycles built-ins plus bundled skins and persists selection',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final ocean = _oceanSkin();
        final c = PlayerController(
          prefs,
          bindAudio: false,
          bundledSkins: [ocean],
        );
        expect(c.availableThemes.map((t) => t.key), [
          'original',
          'bento',
          'modern',
          'json:ocean',
        ]);
        expect(c.activeSkinKey, 'original');
        expect(Skin.key, 'original');

        c.cycleTheme();
        expect(c.activeSkinKey, 'bento');
        expect(c.theme, AppTheme.bento);
        expect(Skin.key, 'bento');

        c.cycleTheme();
        expect(c.activeSkinKey, 'modern');
        expect(Skin.key, 'modern');

        c.cycleTheme();
        expect(c.activeSkinKey, 'json:ocean');
        expect(Skin.key, 'json:ocean');
        expect(Skin.palette.green, const Color(0xFF00CCFF));
        expect(Skin.style, SkinStyle.classic);
        expect(prefs.getString('skinKey'), 'json:ocean');

        c.cycleTheme();
        expect(c.activeSkinKey, 'original');
        expect(Skin.key, 'original');
        expect(prefs.getString('skinKey'), isNull);

        // Select the custom skin directly and restore it on next launch.
        c.setSkinTheme(ocean);
        expect(prefs.getString('skinKey'), 'json:ocean');
        final restored = PlayerController(
          prefs,
          bindAudio: false,
          bundledSkins: [ocean],
        );
        expect(restored.activeSkinKey, 'json:ocean');
        expect(Skin.key, 'json:ocean');
        expect(Skin.palette.accent, const Color(0xFF3399FF));

        // Without the bundled skin available, fall back to the built-in theme.
        final fallback = PlayerController(prefs, bindAudio: false);
        expect(fallback.activeSkinKey, 'original');
        expect(Skin.key, 'original');
        expect(prefs.getString('skinKey'), isNull);
      },
    );

    test(
      'switching back to the same built-in theme clears custom skin',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final ocean = _oceanSkin();
        final c = PlayerController(
          prefs,
          bindAudio: false,
          bundledSkins: [ocean],
        );
        c.setSkinTheme(ocean);
        expect(Skin.key, 'json:ocean');
        c.setTheme(AppTheme.original);
        expect(c.activeSkinKey, 'original');
        expect(Skin.key, 'original');
        expect(prefs.getString('skinKey'), isNull);
      },
    );

    test('persists and restores a .wsz skin path', () async {
      final dir = await Directory.systemTemp.createTemp('amplayer_skin_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/retro.wsz');
      final bytes = _buildZip({
        'pledit.txt': _pledit,
        'viscolor.txt': _fullViscolor(),
      });
      await file.writeAsBytes(bytes);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = PlayerController(prefs, bindAudio: false);
      c.setWszSkin(parseWszSkin(bytes, path: file.path));
      expect(c.activeSkinKey, 'wsz:${file.path}');
      expect(prefs.getString('wszSkinPath'), file.path);
      expect(prefs.getString('skinKey'), 'wsz:${file.path}');
      expect(Skin.palette.playlistText, const Color(0xFF00FF00));

      final restored = PlayerController(prefs, bindAudio: false);
      expect(restored.wszSkin, isNotNull);
      expect(restored.activeSkinKey, 'wsz:${file.path}');
      expect(
        restored.availableThemes.map((t) => t.key),
        contains('wsz:${file.path}'),
      );
      expect(Skin.key, 'wsz:${file.path}');
      expect(Skin.palette.spectrumBaseline, const Color.fromARGB(255, 1, 2, 3));

      // A corrupt file at the persisted path falls back to the built-in theme.
      await file.writeAsBytes([0, 1, 2, 3]);
      final fallback = PlayerController(prefs, bindAudio: false);
      expect(fallback.wszSkin, isNull);
      expect(fallback.activeSkinKey, 'original');
      expect(Skin.key, 'original');
      expect(prefs.getString('wszSkinPath'), isNull);
      expect(prefs.getString('skinKey'), isNull);
    });

    testWidgets('Alt+S cycles themes and the menu lists custom skins', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final ocean = _oceanSkin();
      final c = PlayerController(
        prefs,
        bindAudio: false,
        bundledSkins: [ocean],
      );

      await tester.pumpWidget(AmplayerApp(controller: c));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(c.activeSkinKey, 'original');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      expect(c.activeSkinKey, 'bento');

      c.setSkinTheme(ocean);
      await tester.pump();
      await tester.tap(find.byTooltip('Main menu').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Theme: Ember'), findsNothing);
      expect(find.text('Theme: Ocean'), findsOneWidget);
      expect(find.text('Open skin (.wsz)...'), findsOneWidget);
      await tester.ensureVisible(find.text('Theme: Ocean'));
      await tester.pump();
      await tester.tap(find.text('Theme: Ocean'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(c.activeSkinKey, 'json:ocean');
      expect(Skin.key, 'json:ocean');
    });
  });
}

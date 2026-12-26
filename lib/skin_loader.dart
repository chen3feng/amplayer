import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'skin.dart';

/// Thrown when a skin file (JSON or `.wsz`) cannot be parsed.
class SkinFormatException implements Exception {
  final String message;

  const SkinFormatException(this.message);

  @override
  String toString() => 'SkinFormatException: $message';
}

/// Current version of the JSON skin schema understood by [parseSkinJson].
const int skinSchemaVersion = 1;

const Set<String> _allowedTopLevelKeys = {
  r'$schema',
  'schemaVersion',
  'id',
  'label',
  'description',
  'author',
  'base',
  'style',
  'tokens',
};

final RegExp _skinIdPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');
final RegExp _hexColorPattern = RegExp(r'^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
final RegExp _pleditColorPattern = RegExp(r'#?([0-9a-fA-F]{6})');

/// Parses a colour token in `#RRGGBB` or `#AARRGGBB` form (the leading `#`
/// is optional).
Color parseSkinColor(String value) {
  final match = _hexColorPattern.firstMatch(value.trim());
  if (match == null) {
    throw SkinFormatException(
      'Invalid colour "$value": expected #RRGGBB or #AARRGGBB',
    );
  }
  final hex = match.group(1)!;
  final argb = int.parse(hex, radix: 16);
  return hex.length == 6 ? Color(0xFF000000 | argb) : Color(argb);
}

/// Validates and converts a JSON `tokens` map into palette overrides.
Map<String, Object> parseSkinTokens(Map<String, dynamic> raw) {
  final overrides = <String, Object>{};
  for (final entry in raw.entries) {
    final name = entry.key;
    final value = entry.value;
    final listLength = SkinPalette.listTokenLengths[name];
    if (listLength != null) {
      if (value is! List) {
        throw SkinFormatException(
          'Token "$name" must be a list of $listLength colours',
        );
      }
      if (value.length != listLength) {
        throw SkinFormatException(
          'Token "$name" must have exactly $listLength colours '
          '(got ${value.length})',
        );
      }
      overrides[name] = [
        for (var i = 0; i < value.length; i++)
          _parseTokenColor(name, value[i], index: i),
      ];
    } else if (SkinPalette.colorTokenNames.contains(name)) {
      overrides[name] = _parseTokenColor(name, value);
    } else {
      throw SkinFormatException('Unknown token "$name"');
    }
  }
  return overrides;
}

Color _parseTokenColor(String name, Object? value, {int? index}) {
  final where = index == null ? '"$name"' : '"$name[$index]"';
  if (value is! String) {
    throw SkinFormatException('Token $where must be a colour string');
  }
  try {
    return parseSkinColor(value);
  } on SkinFormatException catch (e) {
    throw SkinFormatException('Token $where: ${e.message}');
  }
}

/// Parses a JSON skin document into a [SkinTheme].
///
/// See `docs/skins.md` for the schema. The palette is built by applying
/// `tokens` over the `base` built-in theme, so a skin can override only the
/// tokens it cares about (or list every token for a full palette).
SkinTheme parseSkinJson(String source, {String? sourcePath}) {
  final dynamic decoded;
  try {
    decoded = jsonDecode(source);
  } on FormatException catch (e) {
    throw SkinFormatException('Invalid JSON: ${e.message}');
  }
  if (decoded is! Map<String, dynamic>) {
    throw SkinFormatException('Skin JSON must be an object');
  }
  return parseSkinMap(decoded, sourcePath: sourcePath);
}

/// Parses an already decoded JSON skin map into a [SkinTheme].
SkinTheme parseSkinMap(Map<String, dynamic> map, {String? sourcePath}) {
  for (final key in map.keys) {
    if (!_allowedTopLevelKeys.contains(key)) {
      throw SkinFormatException('Unknown top-level key "$key"');
    }
  }
  final version = map['schemaVersion'];
  if (version != null) {
    if (version is! int || version != skinSchemaVersion) {
      throw SkinFormatException(
        'Unsupported schemaVersion "$version" (expected $skinSchemaVersion)',
      );
    }
  }
  final rawId = map['id'];
  if (rawId is! String || rawId.isEmpty) {
    throw SkinFormatException('"id" is required and must be a string');
  }
  final id = rawId.trim();
  if (!_skinIdPattern.hasMatch(id)) {
    throw SkinFormatException(
      '"id" must match ${_skinIdPattern.pattern} (lowercase letters, digits, '
      '"-" or "_")',
    );
  }
  if (AppTheme.values.any((t) => t.name == id)) {
    throw SkinFormatException(
      '"id" "$id" is reserved for a built-in theme; choose another id',
    );
  }
  final rawLabel = map['label'];
  if (rawLabel is! String || rawLabel.trim().isEmpty) {
    throw SkinFormatException(
      '"label" is required and must be a non-empty string',
    );
  }
  final label = rawLabel.trim();
  for (final key in const ['description', 'author']) {
    final value = map[key];
    if (value != null && value is! String) {
      throw SkinFormatException('"$key" must be a string');
    }
  }

  var baseTheme = SkinTheme.original;
  final rawBase = map['base'];
  if (rawBase != null) {
    if (rawBase is! String) {
      throw SkinFormatException('"base" must be a string');
    }
    final match = AppTheme.values.where((t) => t.name == rawBase);
    if (match.isEmpty) {
      throw SkinFormatException(
        '"base" must be one of: ${AppTheme.values.map((t) => t.name).join(', ')}',
      );
    }
    baseTheme = SkinTheme.of(match.first);
  }

  var style = baseTheme.style;
  final rawStyle = map['style'];
  if (rawStyle != null) {
    if (rawStyle is! String) {
      throw SkinFormatException('"style" must be a string');
    }
    style = switch (rawStyle) {
      'classic' => SkinStyle.classic,
      'glossy' => SkinStyle.glossy,
      'modern' => SkinStyle.modern,
      _ => throw SkinFormatException(
        '"style" must be one of: classic, glossy, modern',
      ),
    };
  }

  final rawTokens = map['tokens'];
  final Map<String, Object> overrides;
  if (rawTokens == null) {
    overrides = const {};
  } else if (rawTokens is Map<String, dynamic>) {
    overrides = parseSkinTokens(rawTokens);
  } else {
    throw SkinFormatException('"tokens" must be an object');
  }

  final palette = baseTheme.palette.withOverrides(overrides, label: label);
  return SkinTheme('json:$id', label, palette, style, source: sourcePath);
}

/// Loads every JSON skin under `assets/skins/` from [bundle].
///
/// Invalid or unreadable assets are skipped (with a debug log) so one bad
/// bundled skin can never prevent the app from starting. When [assetKeys] is
/// supplied it is used instead of the bundle's asset manifest (useful in
/// tests).
Future<List<SkinTheme>> loadBundledSkins(
  AssetBundle bundle, {
  Iterable<String>? assetKeys,
  String prefix = 'assets/skins/',
}) async {
  List<String> keys;
  if (assetKeys != null) {
    keys = assetKeys.toList()..sort();
  } else {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(bundle);
      keys =
          manifest
              .listAssets()
              .where((k) => k.startsWith(prefix) && k.endsWith('.json'))
              .toList()
            ..sort();
    } catch (e) {
      debugPrint('Unable to read asset manifest for bundled skins: $e');
      return const [];
    }
  }
  final skins = <SkinTheme>[];
  final seen = <String>{};
  for (final key in keys) {
    try {
      final source = await bundle.loadString(key);
      final theme = parseSkinJson(source, sourcePath: key);
      if (!seen.add(theme.key)) {
        debugPrint('Skipping duplicate bundled skin "$key" (${theme.key})');
        continue;
      }
      skins.add(theme);
    } catch (e) {
      debugPrint('Skipping invalid bundled skin "$key": $e');
    }
  }
  return skins;
}

/// Loads a `.wsz` skin from disk synchronously.
SkinTheme loadWszSkinFileSync(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw SkinFormatException('Skin file not found: $path');
  }
  final Uint8List bytes;
  try {
    bytes = file.readAsBytesSync();
  } catch (e) {
    throw SkinFormatException('Unable to read skin file: $e');
  }
  return parseWszSkin(bytes, path: path);
}

/// Reads the classic Winamp `.wsz` files `pledit.txt` (playlist colours and
/// text colours) and `viscolor.txt` (visualizer colours) out of a zip archive
/// and builds a vector [SkinTheme] on top of the classic Original palette.
///
/// Bitmaps inside the archive are ignored. [path] identifies the skin for
/// persistence and is used to derive the label when [label] is omitted.
SkinTheme parseWszSkin(List<int> bytes, {required String path, String? label}) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (e) {
    throw SkinFormatException('Not a valid .wsz (zip) archive: $e');
  }
  if (archive.files.isEmpty) {
    throw const SkinFormatException(
      'Not a valid .wsz (zip) archive: no files found',
    );
  }

  String? pleditText;
  String? viscolorText;
  for (final file in archive.files) {
    if (!file.isFile) continue;
    final name = p.basename(file.name.replaceAll('\\', '/')).toLowerCase();
    if (name != 'pledit.txt' && name != 'viscolor.txt') continue;
    if (name == 'pledit.txt' && pleditText != null) continue;
    if (name == 'viscolor.txt' && viscolorText != null) continue;
    final Uint8List? content;
    try {
      content = file.readBytes();
    } catch (e) {
      throw SkinFormatException('Corrupt archive entry "${file.name}": $e');
    }
    if (content == null) continue;
    var text = utf8.decode(content, allowMalformed: true);
    if (text.startsWith('﻿')) text = text.substring(1);
    if (name == 'pledit.txt') {
      pleditText = text;
    } else {
      viscolorText = text;
    }
  }

  final overrides = <String, Object>{};
  final pledit = pleditText == null ? null : parsePleditColors(pleditText);
  if (pledit != null && pledit.isNotEmpty) {
    overrides.addAll(pleditOverrides(pledit));
  }
  final viscolor = viscolorText == null
      ? null
      : parseViscolorColors(viscolorText);
  if (viscolor != null && viscolor.isNotEmpty) {
    overrides.addAll(viscolorOverrides(viscolor));
  }
  if (overrides.isEmpty) {
    throw const SkinFormatException(
      'This .wsz skin has no usable pledit.txt or viscolor.txt; '
      'bitmap-only skins are not supported yet',
    );
  }

  final skinLabel = (label == null || label.trim().isEmpty)
      ? p.basenameWithoutExtension(path)
      : label.trim();
  final palette = SkinPalette.original.withOverrides(
    overrides,
    label: skinLabel.isEmpty ? 'Custom Skin' : skinLabel,
  );
  return SkinTheme(
    'wsz:$path',
    palette.label,
    palette,
    SkinStyle.classic,
    source: path,
  );
}

/// Parses the `[Text]` colours from a classic `pledit.txt`.
///
/// Returns a map keyed by lowercase Winamp names (`normal`, `current`,
/// `normalbg`, `selectedbg`). Unparseable values are ignored.
Map<String, Color> parsePleditColors(String text) {
  final sections = _parseIni(text);
  final textSection = sections['text'];
  if (textSection == null) return const {};
  final colors = <String, Color>{};
  for (final key in const ['normal', 'current', 'normalbg', 'selectedbg']) {
    final raw = textSection[key];
    if (raw == null) continue;
    final match = _pleditColorPattern.firstMatch(raw);
    if (match == null) continue;
    colors[key] = Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
  }
  return colors;
}

Map<String, Map<String, String>> _parseIni(String text) {
  final sections = <String, Map<String, String>>{};
  Map<String, String>? section;
  for (final rawLine in const LineSplitter().convert(text)) {
    var line = rawLine.trim();
    if (line.isEmpty || line.startsWith(';')) continue;
    if (line.startsWith('[')) {
      final end = line.indexOf(']');
      if (end > 1) {
        final name = line.substring(1, end).trim().toLowerCase();
        section = sections.putIfAbsent(name, () => <String, String>{});
      }
      continue;
    }
    final eq = line.indexOf('=');
    if (eq <= 0 || section == null) continue;
    final key = line.substring(0, eq).trim().toLowerCase();
    var value = line.substring(eq + 1).trim();
    final comment = value.indexOf(';');
    if (comment >= 0) value = value.substring(0, comment).trim();
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1).trim();
    }
    if (key.isNotEmpty && value.isNotEmpty) section[key] = value;
  }
  return sections;
}

/// Maps `pledit.txt` colours onto palette overrides.
Map<String, Object> pleditOverrides(Map<String, Color> colors) {
  final overrides = <String, Object>{};
  final normal = colors['normal'];
  final current = colors['current'];
  final normalBg = colors['normalbg'];
  final selectedBg = colors['selectedbg'];
  if (normalBg != null) {
    overrides['playlistBg'] = [normalBg, _darken(normalBg, 0.5)];
  }
  if (normal != null) {
    overrides['playlistText'] = normal;
    final bg = normalBg ?? SkinPalette.original.playlistBg[0];
    overrides['playlistTextDim'] = Color.lerp(normal, bg, 0.35)!;
  }
  if (current != null) {
    overrides['playlistCurrentText'] = current;
  }
  if (selectedBg != null) {
    overrides['playlistSelected'] = [
      _darken(selectedBg, 0.15),
      _darken(selectedBg, 0.45),
    ];
    overrides['playlistSelectedBorder'] = [
      _lighten(selectedBg, 0.25),
      _darken(selectedBg, 0.55),
    ];
    overrides['playlistCurrent'] = [selectedBg, _darken(selectedBg, 0.3)];
    overrides['playlistCurrentBorder'] = [
      _lighten(selectedBg, 0.35),
      _darken(selectedBg, 0.45),
    ];
  }
  return overrides;
}

/// Parses the RGB triplets of a classic `viscolor.txt`.
///
/// Classic skins store up to 24 lines (`R,G,B`); invalid lines are skipped.
List<Color> parseViscolorColors(String text) {
  final colors = <Color>[];
  for (final rawLine in const LineSplitter().convert(text)) {
    var line = rawLine.trim();
    if (line.isEmpty) continue;
    final semicolon = line.indexOf(';');
    if (semicolon >= 0) line = line.substring(0, semicolon).trim();
    final slashes = line.indexOf('//');
    if (slashes >= 0) line = line.substring(0, slashes).trim();
    if (line.isEmpty) continue;
    final parts = line
        .split(RegExp(r'[\s,]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length < 3) continue;
    final r = int.tryParse(parts[0]);
    final g = int.tryParse(parts[1]);
    final b = int.tryParse(parts[2]);
    if (r == null ||
        g == null ||
        b == null ||
        r < 0 ||
        r > 255 ||
        g < 0 ||
        g > 255 ||
        b < 0 ||
        b > 255) {
      continue;
    }
    colors.add(Color.fromARGB(255, r, g, b));
  }
  return colors;
}

/// Maps classic `viscolor.txt` entries onto palette overrides.
///
/// Index 0 is the visualizer background, index 1 is the grid/baseline colour,
/// indices 2..17 are the spectrum bar colours from top (hot) to bottom
/// (cool), indices 18..22 are oscilloscope colours (unused by the bar
/// visualizer) and index 23 is the peak marker colour.
Map<String, Object> viscolorOverrides(List<Color> colors) {
  final overrides = <String, Object>{};
  if (colors.isEmpty) return overrides;
  final base = SkinPalette.original;
  Color at(int index, Color fallback) =>
      index < colors.length ? colors[index] : fallback;

  overrides['spectrumBackground'] = colors[0];
  if (colors.length > 1) {
    overrides['spectrumBaseline'] = colors[1];
    overrides['spectrumReflection'] = colors[1].withValues(alpha: 0x33 / 255);
  }
  if (colors.length > 2) {
    // Bottom (cool) to top (hot), matching the palette's gradient order.
    overrides['spectrumColors'] = [
      at(17, base.spectrumColors[0]),
      at(14, base.spectrumColors[1]),
      at(11, base.spectrumColors[2]),
      at(8, base.spectrumColors[3]),
      at(5, base.spectrumColors[4]),
    ];
  }
  if (colors.length > 23) {
    overrides['spectrumPeak'] = colors[23];
  }
  return overrides;
}

Color _darken(Color color, double amount) =>
    Color.lerp(color, const Color(0xFF000000), amount)!;

Color _lighten(Color color, double amount) =>
    Color.lerp(color, const Color(0xFFFFFFFF), amount)!;

// Generates every AmPlayer app icon from one vector definition.
//
//     flutter test tool/generate_app_icons_test.dart
//
// The mark is a gold rounded badge holding a dark vinyl record with a gold
// play triangle: warm gold dominates, the record gives it a music identity,
// and it stays readable down to 16 px. Outputs:
//   - Android legacy mipmaps + adaptive icon (foreground, background, monochrome)
//   - macOS AppIcon.appiconset (rounded body with the standard margin + shadow)
//   - Windows app_icon.ico (PNG frames, 16..256 px)
//   - Linux hicolor theme icons for the launcher and GTK window icon

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const double _design = 1024;

ui.Paint _paint(ui.Shader shader, {ui.PaintingStyle style = ui.PaintingStyle.fill}) =>
    ui.Paint()
      ..shader = shader
      ..style = style
      ..isAntiAlias = true;

ui.Path _roundedSquare(double l, double t, double w, double h, double r) => ui.Path()
  ..addRRect(ui.RRect.fromLTRBR(l, t, l + w, t + h, ui.Radius.circular(r)));

/// Gold badge background: metallic diagonal gradient, top-left sheen, warm
/// bottom-right shade, and a beveled rim.
void _drawBadge(ui.Canvas canvas) {
  const radius = 230.0;
  final body = _roundedSquare(0, 0, _design, _design, radius);

  canvas.save();
  canvas.clipPath(body);

  // Base metallic gradient, light at the top-left to deep amber at the bottom-right.
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, _design, _design),
    _paint(
      ui.Gradient.linear(
        const ui.Offset(120, 80),
        const ui.Offset(900, 960),
        const [
          ui.Color(0xFFFFE999),
          ui.Color(0xFFF7CE4F),
          ui.Color(0xFFE7A82B),
          ui.Color(0xFFC98615),
          ui.Color(0xFFA96A0C),
        ],
        const [0.0, 0.26, 0.52, 0.78, 1.0],
      ),
    ),
  );

  // Soft specular highlight in the upper-left.
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, _design, _design),
    _paint(
      ui.Gradient.radial(
        const ui.Offset(320, 250),
        680,
        const [ui.Color(0x59FFFFFF), ui.Color(0x00FFFFFF)],
        const [0.0, 1.0],
      ),
    ),
  );

  // Warm shade in the lower-right so the badge feels rounded.
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, _design, _design),
    _paint(
      ui.Gradient.radial(
        const ui.Offset(900, 920),
        620,
        const [ui.Color(0x4D7A4A05), ui.Color(0x007A4A05)],
        const [0.0, 1.0],
      ),
    ),
  );

  canvas.restore();

  // Beveled rim: bright along the top-left edge, dark along the bottom-right.
  final bevel = _roundedSquare(14, 14, _design - 28, _design - 28, radius - 14);
  canvas.drawPath(
    bevel,
    _paint(
      ui.Gradient.linear(
        const ui.Offset(0, 0),
        const ui.Offset(_design, _design),
        const [
          ui.Color(0xE6FFFFFF),
          ui.Color(0x40FFFFFF),
          ui.Color(0x00FFFFFF),
          ui.Color(0x00FFFFFF),
          ui.Color(0x8C7A4A05),
          ui.Color(0xB37A4A05),
        ],
        const [0.0, 0.3, 0.46, 0.58, 0.82, 1.0],
      ),
      style: ui.PaintingStyle.stroke,
    )..strokeWidth = 12,
  );

  // Crisp outer edge for definition on light backgrounds.
  canvas.drawPath(
    _roundedSquare(4, 4, _design - 8, _design - 8, radius - 4),
    ui.Paint()
      ..color = const ui.Color(0x8C7A4A05)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 8
      ..isAntiAlias = true,
  );
}

/// Dark vinyl record with a gold rim, groove rings and a gold play triangle.
void _drawEmblem(ui.Canvas canvas, {required bool detailed}) {
  const center = ui.Offset(512, 512);
  const discRadius = 318.0;

  if (detailed) {
    // Soft drop shadow under the record.
    canvas.drawCircle(
      center + const ui.Offset(0, 20),
      discRadius - 2,
      ui.Paint()
        ..color = const ui.Color(0x73000000)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 34),
    );
  }

  // Record body: warm near-black with a soft sheen from the upper-left.
  canvas.drawCircle(
    center,
    discRadius,
    _paint(
      ui.Gradient.radial(
        const ui.Offset(420, 400),
        500,
        const [
          ui.Color(0xFF3D2C1B),
          ui.Color(0xFF261C12),
          ui.Color(0xFF130D08),
        ],
        const [0.0, 0.55, 1.0],
      ),
    ),
  );
  // Warm reflection from the gold badge onto the lower-right of the record.
  canvas.drawCircle(
    center,
    discRadius,
    _paint(
      ui.Gradient.radial(
        const ui.Offset(710, 770),
        420,
        const [ui.Color(0x596B4A1A), ui.Color(0x006B4A1A)],
        const [0.0, 1.0],
      ),
    ),
  );

  // Gold rim around the record.
  canvas.drawCircle(
    center,
    discRadius - 7,
    _paint(
      ui.Gradient.linear(
        const ui.Offset(220, 190),
        const ui.Offset(830, 860),
        const [
          ui.Color(0xFFFFF8D8),
          ui.Color(0xFFF7D062),
          ui.Color(0xFFDEA126),
          ui.Color(0xFF9C650B),
        ],
        const [0.0, 0.32, 0.66, 1.0],
      ),
      style: ui.PaintingStyle.stroke,
    )..strokeWidth = 22,
  );
  // Inner and outer definition lines.
  canvas.drawCircle(
    center,
    discRadius - 19,
    ui.Paint()
      ..color = const ui.Color(0x99000000)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 6
      ..isAntiAlias = true,
  );
  canvas.drawCircle(
    center,
    discRadius + 3,
    ui.Paint()
      ..color = const ui.Color(0x997A4A05)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 5
      ..isAntiAlias = true,
  );

  if (detailed) {
    // Concentric groove rings.
    for (final r in const [286.0, 262.0, 238.0]) {
      canvas.drawCircle(
        center,
        r + 4,
        ui.Paint()
          ..color = const ui.Color(0x66000000)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 5
          ..isAntiAlias = true,
      );
      canvas.drawCircle(
        center,
        r,
        ui.Paint()
          ..color = const ui.Color(0x33F3CB63)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 5
          ..isAntiAlias = true,
      );
    }
    // Glossy arc on the upper-left of the record.
    canvas.drawArc(
      ui.Rect.fromCircle(center: center, radius: 290),
      -2.55,
      1.1,
      false,
      ui.Paint()
        ..color = const ui.Color(0x1FFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = ui.StrokeCap.round
        ..isAntiAlias = true,
    );
  }

  // Play triangle, drawn with a thick round-join stroke so its corners are
  // gently rounded.
  final triangle = ui.Path()
    ..moveTo(420, 342)
    ..lineTo(420, 682)
    ..lineTo(716, 512)
    ..close();

  if (detailed) {
    final shadowPaint = ui.Paint()
      ..color = const ui.Color(0x80000000)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 22);
    canvas.save();
    canvas.translate(0, 16);
    canvas.drawPath(triangle, shadowPaint);
    canvas.drawPath(
      triangle,
      ui.Paint()
        ..color = const ui.Color(0x80000000)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 44
        ..strokeJoin = ui.StrokeJoin.round
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 22),
    );
    canvas.restore();
  }

  final goldFill = _paint(
    ui.Gradient.linear(
      const ui.Offset(430, 330),
      const ui.Offset(650, 690),
      const [
        ui.Color(0xFFFFF9DA),
        ui.Color(0xFFFCE27C),
        ui.Color(0xFFF3C043),
        ui.Color(0xFFD2921C),
      ],
      const [0.0, 0.3, 0.68, 1.0],
    ),
  );
  canvas.drawPath(triangle, goldFill);
  canvas.drawPath(
    triangle,
    _paint(
      goldFill.shader!,
      style: ui.PaintingStyle.stroke,
    )
      ..strokeWidth = 44
      ..strokeJoin = ui.StrokeJoin.round,
  );

  if (detailed) {
    // Specular edge along the top-left faces of the triangle.
    canvas.save();
    canvas.clipPath(triangle);
    final shine = ui.Paint()
      ..color = const ui.Color(0x47FFFFFF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = ui.StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawLine(const ui.Offset(442, 358), const ui.Offset(442, 666), shine);
    canvas.drawLine(const ui.Offset(442, 358), const ui.Offset(694, 512), shine);
    canvas.restore();
  }
}

void _drawAppIcon(ui.Canvas canvas, double size) {
  final detailed = size >= 48;
  canvas.scale(size / _design);
  _drawBadge(canvas);
  _drawEmblem(canvas, detailed: detailed);
}

void _drawMacIcon(ui.Canvas canvas, double size) {
  final detailed = size >= 48;
  canvas.scale(size / _design);

  // macOS icon grid: 824 pt body inside 1024, with a soft drop shadow.
  final body = _roundedSquare(100, 100, 824, 824, 185);
  canvas.drawPath(
    body.shift(const ui.Offset(0, 16)),
    ui.Paint()
      ..color = const ui.Color(0x59000000)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 26),
  );
  canvas.drawPath(
    body.shift(const ui.Offset(0, 4)),
    ui.Paint()
      ..color = const ui.Color(0x40000000)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6),
  );

  canvas.save();
  canvas.clipPath(body);
  canvas.translate(100, 100);
  canvas.scale(824 / _design);
  _drawBadge(canvas);
  _drawEmblem(canvas, detailed: detailed);
  canvas.restore();
}

/// Adaptive-icon foreground: emblem only, drawn at 78/108 of the layer so the
/// record sits comfortably inside the 66 dp safe circle.
void _drawAdaptiveForeground(ui.Canvas canvas, double size) {
  final s = size * (78 / 108) / _design;
  canvas.translate((size - _design * s) / 2, (size - _design * s) / 2);
  canvas.scale(s);
  _drawEmblem(canvas, detailed: true);
}

/// Themed-icon silhouette: the record with the play triangle cut out.
void _drawMonochrome(ui.Canvas canvas, double size) {
  final s = size * (78 / 108) / _design;
  canvas.translate((size - _design * s) / 2, (size - _design * s) / 2);
  canvas.scale(s);

  final disc = ui.Path()..addOval(ui.Rect.fromCircle(center: const ui.Offset(512, 512), radius: 322));
  final triangle = ui.Path()
    ..moveTo(420, 342)
    ..lineTo(420, 682)
    ..lineTo(716, 512)
    ..close();
  final cutout = ui.Path.combine(ui.PathOperation.difference, disc, triangle);
  canvas.drawPath(cutout, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
}

Future<Uint8List> _renderPng(int size, void Function(ui.Canvas) paint) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  paint(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

Uint8List _buildIco(List<(int, Uint8List)> frames) {
  final out = BytesBuilder();
  void u16(int v) => out.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(int v) => out.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

  u16(0);
  u16(1);
  u16(frames.length);
  var offset = 6 + 16 * frames.length;
  for (final (size, bytes) in frames) {
    final side = size % 256;
    out.add([side, side, 0, 0]);
    u16(1);
    u16(32);
    u32(bytes.length);
    u32(offset);
    offset += bytes.length;
  }
  for (final (_, bytes) in frames) {
    out.add(bytes);
  }
  return out.toBytes();
}

void main() {
  test('generate app icons', () async {
    final root = Directory.current.path.replaceAll('\\', '/');
    Future<void> write(String relative, List<int> bytes) async {
      final file = File('$root/$relative');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
    }

    // Android legacy launcher icons.
    const androidDensities = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final entry in androidDensities.entries) {
      final png = await _renderPng(entry.value, (c) => _drawAppIcon(c, entry.value.toDouble()));
      await write('android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png', png);
    }

    // Android adaptive icon layers (108 dp layers at each density).
    const adaptiveDensities = {
      'mdpi': 108,
      'hdpi': 162,
      'xhdpi': 216,
      'xxhdpi': 324,
      'xxxhdpi': 432,
    };
    for (final entry in adaptiveDensities.entries) {
      final px = entry.value.toDouble();
      final fg = await _renderPng(entry.value, (c) => _drawAdaptiveForeground(c, px));
      await write('android/app/src/main/res/mipmap-${entry.key}/ic_launcher_foreground.png', fg);
      final mono = await _renderPng(entry.value, (c) => _drawMonochrome(c, px));
      await write('android/app/src/main/res/drawable-${entry.key}/ic_launcher_monochrome.png', mono);
    }

    // macOS AppIcon.appiconset.
    for (final size in const [16, 32, 64, 128, 256, 512, 1024]) {
      final png = await _renderPng(size, (c) => _drawMacIcon(c, size.toDouble()));
      await write('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png', png);
    }

    // Windows ICO (PNG-compressed frames).
    final icoFrames = <(int, Uint8List)>[];
    for (final size in const [16, 20, 24, 32, 40, 48, 64, 128, 256]) {
      final png = await _renderPng(size, (c) => _drawAppIcon(c, size.toDouble()));
      icoFrames.add((size, png));
    }
    await write('windows/runner/resources/app_icon.ico', _buildIco(icoFrames));

    // Linux hicolor theme icons, named after the application ID so the
    // bundled .desktop entry and the GTK window icon both resolve them.
    for (final size in const [16, 24, 32, 48, 64, 128, 256, 512]) {
      final png = await _renderPng(size, (c) => _drawAppIcon(c, size.toDouble()));
      await write(
        'linux/icons/hicolor/${size}x$size/apps/com.chen3feng.amplayer.png',
        png,
      );
    }

    // Preview render kept out of the repository tree.
    final previewDir = Directory('$root/build/icon_preview')..createSync(recursive: true);
    File('${previewDir.path}/app_icon_1024.png').writeAsBytesSync(
      await _renderPng(1024, (c) => _drawAppIcon(c, 1024)),
    );
    File('${previewDir.path}/mac_icon_1024.png').writeAsBytesSync(
      await _renderPng(1024, (c) => _drawMacIcon(c, 1024)),
    );
    // A small sheet on light and dark backgrounds to check legibility.
    final sheet = await _renderSheet();
    File('${previewDir.path}/sizes.png').writeAsBytesSync(sheet);
  });
}

Future<Uint8List> _renderSheet() async {
  const width = 720;
  const height = 420;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  // Left half light, right half dark.
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFF4F4F4),
  );
  canvas.drawRect(
    ui.Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF1E1E1E),
  );
  const sizes = [16, 24, 32, 48, 64, 128];
  var x = 20.0;
  for (final size in sizes) {
    for (final dark in [false, true]) {
      final ox = dark ? width / 2 + (x - 20) : x;
      final record = ui.PictureRecorder();
      final c = ui.Canvas(record);
      c.translate(ox, 40);
      _drawAppIcon(c, size.toDouble());
      canvas.drawPicture(record.endRecording());
    }
    x += size + 24;
  }
  var y = 210.0;
  x = 20.0;
  for (final size in [16, 24, 32, 48, 64, 128]) {
    final record = ui.PictureRecorder();
    final c = ui.Canvas(record);
    c.translate(x, y);
    _drawMacIcon(c, size.toDouble());
    canvas.drawPicture(record.endRecording());
    x += size + 24;
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

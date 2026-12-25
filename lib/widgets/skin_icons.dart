import 'package:flutter/material.dart';

import '../skin.dart';

enum SkinIconType {
  play,
  pause,
  stop,
  prev,
  next,
  eject,
  shuffle,
  repeat,
  repeatOne,
  crossfade,
  minimize,
  close,
  maximize,
  arrowDown,
  logo,
  grip,
  list,
  window,
  plus,
  minus,
  volume,
  mute,
}

/// Crisp, anti-aliased vector icon set for the remastered skin.
class SkinIcon extends StatelessWidget {
  final SkinIconType type;
  final double size;
  final Color? color;

  const SkinIcon(this.type, {super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    final effective = color ?? Skin.onButton;
    final icon = CustomPaint(
      size: Size.square(size),
      painter: _SkinIconPainter(type, effective),
    );
    final emboss =
        Skin.style.isClassic &&
        type != SkinIconType.logo &&
        (effective == Skin.onButton || effective == Skin.green);
    if (!emboss) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform.translate(
          offset: const Offset(0.8, 0.8),
          child: CustomPaint(
            size: Size.square(size),
            painter: _SkinIconPainter(
              type,
              Skin.panelHi.withValues(alpha: 0.95),
            ),
          ),
        ),
        icon,
      ],
    );
  }
}

class _SkinIconPainter extends CustomPainter {
  final SkinIconType type;
  final Color color;

  _SkinIconPainter(this.type, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 10.0;
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = color
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Offset p(double x, double y) => Offset(x * u, y * u);
    Path tri(
      double x1,
      double y1,
      double x2,
      double y2,
      double x3,
      double y3,
    ) => Path()
      ..moveTo(x1 * u, y1 * u)
      ..lineTo(x2 * u, y2 * u)
      ..lineTo(x3 * u, y3 * u)
      ..close();

    void fillRounded(Path path) {
      canvas.drawPath(path, fill);
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7 * u
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      );
    }

    void line(double x1, double y1, double x2, double y2) {
      canvas.drawLine(p(x1, y1), p(x2, y2), stroke);
    }

    switch (type) {
      case SkinIconType.play:
        fillRounded(tri(2.4, 1.2, 8.8, 5.0, 2.4, 8.8));
        break;

      case SkinIconType.pause:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(2.0 * u, 1.5 * u, 2.3 * u, 7.0 * u),
            Radius.circular(0.4 * u),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(5.7 * u, 1.5 * u, 2.3 * u, 7.0 * u),
            Radius.circular(0.4 * u),
          ),
          fill,
        );
        break;

      case SkinIconType.stop:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(1.9 * u, 1.9 * u, 6.2 * u, 6.2 * u),
            Radius.circular(0.5 * u),
          ),
          fill,
        );
        break;

      case SkinIconType.prev:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(1.2 * u, 1.6 * u, 1.6 * u, 6.8 * u),
            Radius.circular(0.3 * u),
          ),
          fill,
        );
        fillRounded(tri(8.8, 1.6, 3.4, 5.0, 8.8, 8.4));
        break;

      case SkinIconType.next:
        fillRounded(tri(1.2, 1.6, 6.6, 5.0, 1.2, 8.4));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(7.2 * u, 1.6 * u, 1.6 * u, 6.8 * u),
            Radius.circular(0.3 * u),
          ),
          fill,
        );
        break;

      case SkinIconType.eject:
        fillRounded(tri(5.0, 1.0, 9.0, 6.0, 1.0, 6.0));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(1.2 * u, 7.0 * u, 7.6 * u, 1.7 * u),
            Radius.circular(0.4 * u),
          ),
          fill,
        );
        break;

      case SkinIconType.minimize:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(1.8 * u, 6.9 * u, 6.4 * u, 1.6 * u),
            Radius.circular(0.4 * u),
          ),
          fill,
        );
        break;

      case SkinIconType.close:
        line(2.0, 2.0, 8.0, 8.0);
        line(8.0, 2.0, 2.0, 8.0);
        break;

      case SkinIconType.maximize:
        canvas.drawPath(
          Path()
            ..moveTo(1.8 * u, 1.8 * u)
            ..lineTo(4.8 * u, 5.0 * u)
            ..lineTo(1.8 * u, 8.2 * u),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5.2 * u, 1.8 * u)
            ..lineTo(8.2 * u, 5.0 * u)
            ..lineTo(5.2 * u, 8.2 * u),
          stroke,
        );
        break;

      case SkinIconType.arrowDown:
        fillRounded(tri(1.6, 2.8, 8.4, 2.8, 5.0, 7.4));
        break;

      case SkinIconType.shuffle:
        line(1.2, 2.2, 8.2, 7.4);
        line(1.2, 7.8, 8.2, 2.6);
        canvas.drawPath(
          Path()
            ..moveTo(5.8 * u, 8.0 * u)
            ..lineTo(8.8 * u, 7.8 * u)
            ..lineTo(8.4 * u, 4.8 * u),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5.8 * u, 2.0 * u)
            ..lineTo(8.8 * u, 2.2 * u)
            ..lineTo(8.4 * u, 5.2 * u),
          stroke,
        );
        break;

      case SkinIconType.repeat:
        line(1.6, 3.4, 8.2, 3.4);
        canvas.drawPath(
          Path()
            ..moveTo(6.4 * u, 1.8 * u)
            ..lineTo(8.4 * u, 3.4 * u)
            ..lineTo(6.4 * u, 5.0 * u),
          stroke,
        );
        line(8.4, 6.6, 1.8, 6.6);
        canvas.drawPath(
          Path()
            ..moveTo(3.6 * u, 5.0 * u)
            ..lineTo(1.6 * u, 6.6 * u)
            ..lineTo(3.6 * u, 8.2 * u),
          stroke,
        );
        break;

      case SkinIconType.repeatOne:
        line(1.6, 3.4, 8.2, 3.4);
        canvas.drawPath(
          Path()
            ..moveTo(6.4 * u, 1.8 * u)
            ..lineTo(8.4 * u, 3.4 * u)
            ..lineTo(6.4 * u, 5.0 * u),
          stroke,
        );
        line(8.4, 6.6, 1.8, 6.6);
        canvas.drawPath(
          Path()
            ..moveTo(3.6 * u, 5.0 * u)
            ..lineTo(1.6 * u, 6.6 * u)
            ..lineTo(3.6 * u, 8.2 * u),
          stroke,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: '1',
            style: TextStyle(
              fontFamily: 'BarlowSemiCondensed',
              fontSize: 4.6 * u,
              fontWeight: FontWeight.w800,
              color: color,
              height: 1.0,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(5.0 * u - tp.width / 2, 5.0 * u - tp.height / 2),
        );
        break;

      case SkinIconType.crossfade:
        // Four-way diagonal cross.
        line(2.0, 2.0, 8.0, 8.0);
        line(8.0, 2.0, 2.0, 8.0);
        canvas.drawPath(
          Path()
            ..moveTo(6.0 * u, 8.0 * u)
            ..lineTo(8.4 * u, 8.4 * u)
            ..lineTo(8.0 * u, 6.0 * u),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(4.0 * u, 8.0 * u)
            ..lineTo(1.6 * u, 8.4 * u)
            ..lineTo(2.0 * u, 6.0 * u),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(6.0 * u, 2.0 * u)
            ..lineTo(8.4 * u, 1.6 * u)
            ..lineTo(8.0 * u, 4.0 * u),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(4.0 * u, 2.0 * u)
            ..lineTo(1.6 * u, 1.6 * u)
            ..lineTo(2.0 * u, 4.0 * u),
          stroke,
        );
        break;

      case SkinIconType.list:
        for (final y in [2.3, 5.0, 7.7]) {
          canvas.drawCircle(p(1.6, y), 0.7 * u, fill);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(3.0 * u, (y - 0.6) * u, 5.8 * u, 1.2 * u),
              Radius.circular(0.4 * u),
            ),
            fill,
          );
        }
        break;

      case SkinIconType.window:
        final r1 = RRect.fromRectAndRadius(
          Rect.fromLTWH(1.4 * u, 1.4 * u, 5.6 * u, 5.6 * u),
          Radius.circular(0.5 * u),
        );
        canvas.drawRRect(
          r1,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1 * u,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(4.0 * u, 4.0 * u, 4.6 * u, 4.6 * u),
            Radius.circular(0.5 * u),
          ),
          fill,
        );
        break;

      case SkinIconType.plus:
        line(1.8, 5.0, 8.2, 5.0);
        line(5.0, 1.8, 5.0, 8.2);
        break;

      case SkinIconType.minus:
        line(1.8, 5.0, 8.2, 5.0);
        break;

      case SkinIconType.volume:
        fillRounded(
          Path()
            ..moveTo(1.0 * u, 3.6 * u)
            ..lineTo(2.8 * u, 3.6 * u)
            ..lineTo(5.2 * u, 1.5 * u)
            ..lineTo(5.2 * u, 8.5 * u)
            ..lineTo(2.8 * u, 6.4 * u)
            ..lineTo(1.0 * u, 6.4 * u)
            ..close(),
        );
        canvas.drawArc(
          Rect.fromCircle(center: p(5.4, 5.0), radius: 1.9 * u),
          -0.95,
          1.9,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromCircle(center: p(5.4, 5.0), radius: 3.5 * u),
          -0.95,
          1.9,
          false,
          stroke,
        );
        break;

      case SkinIconType.mute:
        fillRounded(
          Path()
            ..moveTo(1.0 * u, 3.6 * u)
            ..lineTo(2.8 * u, 3.6 * u)
            ..lineTo(5.2 * u, 1.5 * u)
            ..lineTo(5.2 * u, 8.5 * u)
            ..lineTo(2.8 * u, 6.4 * u)
            ..lineTo(1.0 * u, 6.4 * u)
            ..close(),
        );
        line(6.4, 3.3, 9.1, 6.7);
        line(9.1, 3.3, 6.4, 6.7);
        break;

      case SkinIconType.grip:
        final gp = Paint()
          ..color = color
          ..strokeWidth = 0.9 * u
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true;
        for (var i = 0; i < 3; i++) {
          final off = 2.2 + i * 2.6;
          canvas.drawLine(
            Offset((10 - off) * u, 10 * u),
            Offset(10 * u, (10 - off) * u),
            gp,
          );
        }
        break;

      case SkinIconType.logo:
        // Faceted gold mark inspired by the Flutter app icon: two diagonal
        // ribbons with a folded, darker facet at the lower right.
        Path poly(List<List<double>> pts) => Path()
          ..addPolygon([for (final q in pts) Offset(q[0] * u, q[1] * u)], true);
        final upper = poly([
          [5.803, 0.500],
          [8.516, 0.500],
          [2.721, 6.294],
          [1.365, 4.938],
        ]);
        final lower = poly([
          [5.803, 4.692],
          [8.516, 4.692],
          [4.817, 8.390],
          [3.461, 7.034],
        ]);
        final fold = poly([
          [3.461, 7.034],
          [6.173, 7.034],
          [4.817, 8.390],
        ]);
        final deep = poly([
          [6.173, 7.034],
          [8.639, 9.500],
          [5.927, 9.500],
          [4.817, 8.390],
        ]);
        final all = Path()
          ..addPath(upper, Offset.zero)
          ..addPath(lower, Offset.zero)
          ..addPath(fold, Offset.zero)
          ..addPath(deep, Offset.zero);
        canvas.drawShadow(all, const Color(0x99000000), 0.8 * u, false);
        final rect = Rect.fromLTWH(0, 0, size.width, size.height);
        Paint gradient(
          List<Color> colors,
          List<double>? stops, {
          Alignment begin = Alignment.topRight,
          Alignment end = Alignment.bottomLeft,
        }) => Paint()
          ..shader = LinearGradient(
            begin: begin,
            end: end,
            colors: colors,
            stops: stops,
          ).createShader(rect)
          ..isAntiAlias = true;
        canvas.drawPath(
          upper,
          gradient(
            [
              const Color(0xFFFFF4B8),
              const Color(0xFFF8DF6A),
              const Color(0xFFE5BC32),
            ],
            const [0.0, 0.55, 1.0],
          ),
        );
        canvas.drawPath(
          lower,
          gradient(
            [
              const Color(0xFFFFED9A),
              const Color(0xFFF2CF4A),
              const Color(0xFFD3A722),
            ],
            const [0.0, 0.55, 1.0],
          ),
        );
        canvas.drawPath(
          fold,
          gradient([const Color(0xFFD9AE24), const Color(0xFFB58512)], null),
        );
        canvas.drawPath(
          deep,
          gradient(
            [
              const Color(0xFFB5891A),
              const Color(0xFF8A640C),
              const Color(0xFF5E4204),
            ],
            const [0.0, 0.5, 1.0],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        );
        final outline = Paint()
          ..color = const Color(0xCC6B4E06)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.18 * u
          ..strokeJoin = StrokeJoin.round
          ..isAntiAlias = true;
        for (final path in [upper, lower, fold, deep]) {
          canvas.drawPath(path, outline);
        }
        // Soft specular edges for a polished metal look.
        final highlight = Paint()
          ..color = const Color(0x66FFFFFF)
          ..strokeWidth = 0.28 * u
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true;
        canvas.drawLine(p(5.95, 0.78), p(8.25, 0.78), highlight);
        canvas.drawLine(p(5.55, 0.95), p(1.85, 4.65), highlight);
        canvas.drawLine(p(5.95, 4.97), p(8.25, 4.97), highlight);
        canvas.drawLine(p(5.55, 5.15), p(3.75, 6.95), highlight);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _SkinIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}

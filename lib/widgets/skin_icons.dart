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
        // Miniature of the app icon: a gold rounded badge holding a dark
        // vinyl record with a gold play triangle.
        final rect = Rect.fromLTWH(0, 0, size.width, size.height);
        final badge = Path()
          ..addRRect(
            RRect.fromLTRBR(
              0.4 * u,
              0.4 * u,
              9.6 * u,
              9.6 * u,
              Radius.circular(2.1 * u),
            ),
          );
        canvas.drawShadow(badge, const Color(0x99000000), 0.5 * u, false);
        canvas.drawPath(
          badge,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFE999),
                Color(0xFFF7CE4F),
                Color(0xFFE7A82B),
                Color(0xFFC98615),
                Color(0xFFA96A0C),
              ],
              stops: [0.0, 0.26, 0.52, 0.78, 1.0],
            ).createShader(rect)
            ..isAntiAlias = true,
        );
        // Soft sheen on the upper-left of the badge.
        canvas.save();
        canvas.clipPath(badge);
        canvas.drawRect(
          rect,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-0.4, -0.5),
              radius: 0.9,
              colors: [Color(0x59FFFFFF), Color(0x00FFFFFF)],
            ).createShader(rect)
            ..isAntiAlias = true,
        );
        canvas.restore();
        // Beveled rim, bright on the top-left and dark on the bottom-right.
        canvas.drawPath(
          Path()
            ..addRRect(
              RRect.fromLTRBR(
                0.58 * u,
                0.58 * u,
                9.42 * u,
                9.42 * u,
                Radius.circular(1.92 * u),
              ),
            ),
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xE6FFFFFF),
                Color(0x00FFFFFF),
                Color(0x00FFFFFF),
                Color(0xB37A4A05),
              ],
              stops: [0.0, 0.42, 0.58, 1.0],
            ).createShader(rect)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.16 * u
            ..isAntiAlias = true,
        );
        canvas.drawPath(
          badge,
          Paint()
            ..color = const Color(0x8C7A4A05)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.09 * u
            ..isAntiAlias = true,
        );

        final discCenter = p(5, 5);
        final discRect = Rect.fromCircle(center: discCenter, radius: 3.12 * u);
        canvas.drawCircle(
          discCenter + Offset(0, 0.16 * u),
          3.05 * u,
          Paint()
            ..color = const Color(0x73000000)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.35 * u),
        );
        canvas.drawCircle(
          discCenter,
          3.12 * u,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-0.35, -0.4),
              radius: 0.85,
              colors: [
                Color(0xFF3D2C1B),
                Color(0xFF261C12),
                Color(0xFF130D08),
              ],
              stops: [0.0, 0.55, 1.0],
            ).createShader(discRect)
            ..isAntiAlias = true,
        );
        canvas.drawCircle(
          discCenter,
          3.03 * u,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFF8D8),
                Color(0xFFF7D062),
                Color(0xFFDEA126),
                Color(0xFF9C650B),
              ],
              stops: [0.0, 0.32, 0.66, 1.0],
            ).createShader(discRect)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.24 * u
            ..isAntiAlias = true,
        );
        canvas.drawCircle(
          discCenter,
          2.92 * u,
          Paint()
            ..color = const Color(0x99000000)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.08 * u
            ..isAntiAlias = true,
        );
        canvas.drawCircle(
          discCenter,
          3.17 * u,
          Paint()
            ..color = const Color(0x997A4A05)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.07 * u
            ..isAntiAlias = true,
        );
        for (final r in const [2.72, 2.48]) {
          canvas.drawCircle(
            discCenter,
            r * u,
            Paint()
              ..color = const Color(0x4DF3CB63)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.07 * u
              ..isAntiAlias = true,
          );
        }

        final tri = Path()
          ..moveTo(4.15 * u, 3.38 * u)
          ..lineTo(4.15 * u, 6.62 * u)
          ..lineTo(6.95 * u, 5.0 * u)
          ..close();
        canvas.drawPath(
          tri,
          Paint()
            ..color = const Color(0x73000000)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.22 * u),
        );
        final goldFill = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFF9DA),
              Color(0xFFFCE27C),
              Color(0xFFF3C043),
              Color(0xFFD2921C),
            ],
            stops: [0.0, 0.3, 0.68, 1.0],
          ).createShader(rect)
          ..isAntiAlias = true;
        canvas.drawPath(tri, goldFill);
        canvas.drawPath(
          tri,
          Paint()
            ..shader = goldFill.shader
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.44 * u
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true,
        );
        canvas.save();
        canvas.clipPath(tri);
        final shine = Paint()
          ..color = const Color(0x47FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.1 * u
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true;
        canvas.drawLine(p(4.36, 3.55), p(4.36, 6.45), shine);
        canvas.drawLine(p(4.36, 3.55), p(6.78, 5.0), shine);
        canvas.restore();
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _SkinIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}

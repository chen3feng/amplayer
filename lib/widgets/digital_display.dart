import 'package:flutter/material.dart';

import '../skin.dart';

/// High-resolution seven-segment display used for the elapsed time.
class SevenSegmentDisplay extends StatelessWidget {
  final String text;
  final double height;
  final Color? color;
  final Color? dimColor;

  const SevenSegmentDisplay({
    super.key,
    required this.text,
    this.height = 42,
    this.color,
    this.dimColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = height * 0.11;
    final digitW = height * 0.46;
    final gap = height * 0.14;
    final colonW = t + height * 0.04;

    var width = 0.0;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == ':') {
        width += colonW;
      } else if (ch == '-' || ch == ' ') {
        width += digitW * 0.55;
      } else {
        width += digitW;
      }
      if (i < text.length - 1) width += gap;
    }

    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SevenSegPainter(
          text: text,
          h: height,
          color: color ?? Skin.displayColor,
          dim: dimColor ?? Skin.displayDim,
        ),
      ),
    );
  }
}

class _SevenSegPainter extends CustomPainter {
  final String text;
  final double h;
  final Color color;
  final Color dim;

  _SevenSegPainter({
    required this.text,
    required this.h,
    required this.color,
    required this.dim,
  });

  static const Map<String, String> _map = {
    '0': 'abcdef',
    '1': 'bc',
    '2': 'abged',
    '3': 'abgcd',
    '4': 'fgbc',
    '5': 'afgcd',
    '6': 'afgedc',
    '7': 'abc',
    '8': 'abcdefg',
    '9': 'abcdfg',
    '-': 'g',
  };

  @override
  void paint(Canvas canvas, Size size) {
    final t = h * 0.11;
    final w = h * 0.46;
    final gap = h * 0.14;
    final colonW = t + h * 0.04;
    final radius = Radius.circular(t * 0.42);

    final dimPaint = Paint()
      ..color = dim
      ..isAntiAlias = true;
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..isAntiAlias = true
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, t * 0.6);
    final litPaint = Paint()
      ..color = color
      ..isAntiAlias = true;

    var x = 0.0;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == ':') {
        final dot = t * 1.15;
        final xDot = x + (colonW - dot) / 2;
        for (final fy in const [0.3, 0.7]) {
          final r = RRect.fromRectAndRadius(
            Rect.fromLTWH(xDot, h * fy - dot / 2, dot, dot),
            Radius.circular(dot * 0.3),
          );
          canvas.drawRRect(r, dimPaint);
          canvas.drawRRect(r, glowPaint);
          canvas.drawRRect(r, litPaint);
        }
        x += colonW + gap;
        continue;
      }

      final segs = _map[ch];
      if (segs == null) {
        // Space or unsupported character.
        x += w * 0.55 + gap;
        continue;
      }

      final mid = (h - t) / 2;
      final vh = mid - t / 2;
      final segments = <String, RRect>{
        'a': RRect.fromRectAndRadius(
          Rect.fromLTWH(x + t / 2, 0, w - t, t),
          radius,
        ),
        'g': RRect.fromRectAndRadius(
          Rect.fromLTWH(x + t / 2, mid, w - t, t),
          radius,
        ),
        'd': RRect.fromRectAndRadius(
          Rect.fromLTWH(x + t / 2, h - t, w - t, t),
          radius,
        ),
        'f': RRect.fromRectAndRadius(Rect.fromLTWH(x, t / 2, t, vh), radius),
        'b': RRect.fromRectAndRadius(
          Rect.fromLTWH(x + w - t, t / 2, t, vh),
          radius,
        ),
        'e': RRect.fromRectAndRadius(Rect.fromLTWH(x, mid + t, t, vh), radius),
        'c': RRect.fromRectAndRadius(
          Rect.fromLTWH(x + w - t, mid + t, t, vh),
          radius,
        ),
      };

      for (final e in segments.entries) {
        if (!segs.contains(e.key)) canvas.drawRRect(e.value, dimPaint);
      }
      for (final e in segments.entries) {
        if (segs.contains(e.key)) canvas.drawRRect(e.value, glowPaint);
      }
      for (final e in segments.entries) {
        if (segs.contains(e.key)) canvas.drawRRect(e.value, litPaint);
      }

      x += w + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _SevenSegPainter old) =>
      old.text != text || old.color != color || old.h != h;
}

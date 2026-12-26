import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../skin.dart';

import 'package:flutter/scheduler.dart';

import '../state/spectrum_data.dart';

/// Animated spectrum analyzer bars for the main display.
///
/// Uses real FFT data from [spectrum] when the audio engine is emitting it,
/// and falls back to a simulated animation otherwise (paused, tests, ...).
class SpectrumVisualizer extends StatefulWidget {
  final bool playing;
  final double width;
  final double height;
  final int barCount;
  final SpectrumData? spectrum;

  const SpectrumVisualizer({
    super.key,
    required this.playing,
    this.width = 236,
    this.height = 58,
    this.barCount = 28,
    this.spectrum,
  });

  @override
  State<SpectrumVisualizer> createState() => _SpectrumVisualizerState();
}

class _SpectrumVisualizerState extends State<SpectrumVisualizer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final List<double> _levels;
  late final List<double> _peaks;
  Duration _last = Duration.zero;
  double _time = 0;

  @override
  void initState() {
    super.initState();
    _levels = List<double>.filled(widget.barCount, 0.03);
    _peaks = List<double>.filled(widget.barCount, 0.0);
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    var dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (dt <= 0) return;
    dt = dt.clamp(0.0, 0.1);
    _time += dt;

    final t = _time;
    final n = widget.barCount;
    final spec = widget.spectrum;
    final live = spec != null && spec.live && spec.barCount == n;
    for (var i = 0; i < n; i++) {
      double target = 0.02;
      if (widget.playing) {
        if (live) {
          target = spec.targets[i].clamp(0.03, 1.0);
        } else {
          final x = n == 1 ? 0.0 : i / (n - 1);
          final bassWeight = 1.0 - x * 0.62;
          final w1 = 0.5 + 0.5 * math.sin(t * 5.9 + i * 0.52);
          final w2 = 0.5 + 0.5 * math.sin(t * 11.3 + i * 1.31 + 1.7);
          final w3 = 0.5 + 0.5 * math.sin(t * 2.3 + i * 0.23 + 0.6);
          target =
              (0.14 + 0.86 * w1 * w2) * (0.45 + 0.55 * w3) * bassWeight * 1.9 +
              0.04;
          target = target.clamp(0.03, 1.0);
        }
      }
      final speed = target > _levels[i]
          ? (live ? 0.65 : 0.5)
          : (live ? 0.24 : 0.16);
      final k = 1 - math.pow(1 - speed, dt * 60);
      _levels[i] += (target - _levels[i]) * k.toDouble();
      if (_levels[i] >= _peaks[i]) {
        _peaks[i] = _levels[i];
      } else {
        _peaks[i] = math.max(0.0, _peaks[i] - dt * 0.5);
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: CustomPaint(
        painter: _SpectrumPainter(
          levels: _levels,
          peaks: _peaks,
          playing: widget.playing,
        ),
      ),
    );
  }
}

class _SpectrumPainter extends CustomPainter {
  final List<double> levels;
  final List<double> peaks;
  final bool playing;

  _SpectrumPainter({
    required this.levels,
    required this.peaks,
    required this.playing,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = levels.length;
    const gap = 2.4;
    final barW = (size.width - gap * (n - 1)) / n;
    final baseY = size.height - 2;
    final maxH = size.height - 6;

    if (Skin.spectrumBackground.a > 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = Skin.spectrumBackground,
      );
    }

    final shader = ui.Gradient.linear(
      Offset(0, baseY),
      Offset(0, baseY - maxH),
      Skin.spectrumColors,
      const [0.0, 0.5, 0.78, 0.9, 1.0],
    );
    final barPaint = Paint()
      ..shader = shader
      ..isAntiAlias = true;

    for (var i = 0; i < n; i++) {
      final x = i * (barW + gap);
      final lv = levels[i].clamp(0.0, 1.0);
      final h = math.max(2.0, lv * maxH);
      final rect = Rect.fromLTWH(x, baseY - h, barW, h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.0)),
        barPaint,
      );

      final pk = peaks[i].clamp(0.0, 1.0);
      if (pk > 0.05) {
        final py = baseY - pk * maxH;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, py - 3.2, barW, 2.0),
            const Radius.circular(0.8),
          ),
          Paint()
            ..color = Skin.spectrumPeak.withValues(
              alpha: playing ? 0.95 : 0.45,
            ),
        );
      }
    }

    // Baseline
    canvas.drawRect(
      Rect.fromLTWH(0, baseY, size.width, 1.5),
      Paint()..color = Skin.spectrumBaseline,
    );
    // Faint reflection ticks under the baseline
    final refl = Paint()..color = Skin.spectrumReflection;
    for (var i = 0; i < n; i += 2) {
      final x = i * (barW + gap);
      canvas.drawRect(Rect.fromLTWH(x, baseY + 2.2, barW, 1.4), refl);
    }
  }

  @override
  bool shouldRepaint(covariant _SpectrumPainter old) => true;
}

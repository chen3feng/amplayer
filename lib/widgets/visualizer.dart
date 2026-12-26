import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../skin.dart';
import '../state/spectrum_data.dart';
import '../state/visualizer_settings.dart';

/// Animated spectrum bars or oscilloscope for the main display.
///
/// Uses real FFT / waveform data from [spectrum] when the audio engine is
/// emitting it, and falls back to a simulated animation otherwise (paused,
/// tests, ...). Repaints through a [Listenable] passed to the painter so the
/// widget tree is not rebuilt on every animation frame.
class SpectrumVisualizer extends StatefulWidget {
  final bool playing;
  final double width;
  final double height;
  final int barCount;
  final SpectrumData? spectrum;
  final VisualizerMode mode;
  final VisualizerStyle style;

  const SpectrumVisualizer({
    super.key,
    required this.playing,
    this.width = 236,
    this.height = 58,
    this.barCount = 28,
    this.spectrum,
    this.mode = VisualizerMode.bars,
    this.style = VisualizerStyle.classic,
  });

  @override
  State<SpectrumVisualizer> createState() => _SpectrumVisualizerState();
}

class _VisualizerFrame extends ChangeNotifier {
  void markNeedsPaint() => notifyListeners();
}

class _SpectrumVisualizerState extends State<SpectrumVisualizer>
    with SingleTickerProviderStateMixin {
  static const int _wavePoints = SpectrumData.defaultWaveformCount;

  late final Ticker _ticker;
  final _VisualizerFrame _frame = _VisualizerFrame();
  late List<double> _levels;
  late List<double> _peaks;
  late final List<double> _wave;
  Duration _last = Duration.zero;
  double _time = 0;

  @override
  void initState() {
    super.initState();
    _levels = List<double>.filled(widget.barCount, 0.03);
    _peaks = List<double>.filled(widget.barCount, 0.0);
    _wave = List<double>.filled(_wavePoints, 0.0);
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(covariant SpectrumVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.barCount != widget.barCount) {
      _levels = List<double>.filled(widget.barCount, 0.03);
      _peaks = List<double>.filled(widget.barCount, 0.0);
    }
  }

  @override
  void dispose() {
    _frameDisposed = true;
    _ticker.dispose();
    _frame.dispose();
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
    final liveWave =
        spec != null &&
        spec.live &&
        spec.waveformLive &&
        spec.waveform.isNotEmpty;
    var changed = false;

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
      final nextLevel = _levels[i] + (target - _levels[i]) * k.toDouble();
      if ((nextLevel - _levels[i]).abs() > 1e-5) changed = true;
      _levels[i] = nextLevel;
      if (_levels[i] >= _peaks[i]) {
        final nextPeak = _levels[i];
        if ((nextPeak - _peaks[i]).abs() > 1e-5) changed = true;
        _peaks[i] = nextPeak;
      } else {
        final nextPeak = math.max(0.0, _peaks[i] - dt * 0.5);
        if ((nextPeak - _peaks[i]).abs() > 1e-5) changed = true;
        _peaks[i] = nextPeak;
      }
    }

    for (var i = 0; i < _wavePoints; i++) {
      double target = 0.0;
      if (widget.playing) {
        if (liveWave) {
          final src = spec.waveform;
          final pos = _wavePoints == 1
              ? 0.0
              : i * (src.length - 1) / (_wavePoints - 1);
          final lo = pos.floor().clamp(0, src.length - 1);
          final hi = (lo + 1).clamp(0, src.length - 1);
          final frac = pos - lo;
          target = (src[lo] * (1 - frac) + src[hi] * frac)
              .clamp(-1.0, 1.0)
              .toDouble();
        } else {
          final x = i / (_wavePoints - 1);
          final envelope = 0.62 + 0.38 * math.sin(t * 2.7 + 0.8);
          target =
              (math.sin(x * math.pi * 4 + t * 6.2) * 0.55 +
                  math.sin(x * math.pi * 9 - t * 9.1 + 1.3) * 0.28 +
                  math.sin(x * math.pi * 15 + t * 13.7) * 0.12) *
              envelope *
              0.9;
          target = target.clamp(-1.0, 1.0);
        }
      }
      final speed = liveWave ? 0.7 : 0.55;
      final k = 1 - math.pow(1 - speed, dt * 60);
      final next = _wave[i] + (target - _wave[i]) * k.toDouble();
      if ((next - _wave[i]).abs() > 1e-5) changed = true;
      _wave[i] = next;
    }

    if (changed && !_frameDisposed) _frame.markNeedsPaint();
  }

  bool _frameDisposed = false;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: CustomPaint(
          painter: VisualizerPainter(
            levels: _levels,
            peaks: _peaks,
            waveform: _wave,
            playing: widget.playing,
            mode: widget.mode,
            style: widget.style,
            palette: Skin.palette,
            repaint: _frame,
          ),
        ),
      ),
    );
  }
}

/// Paints the main-display visualizer for the active mode/style.
///
/// Kept public so tests can verify repaint decisions and exercise painting
/// without mounting a ticker.
class VisualizerPainter extends CustomPainter {
  final List<double> levels;
  final List<double> peaks;
  final List<double> waveform;
  final bool playing;
  final VisualizerMode mode;
  final VisualizerStyle style;
  final SkinPalette palette;

  VisualizerPainter({
    required this.levels,
    required this.peaks,
    required this.waveform,
    required this.playing,
    required this.mode,
    required this.style,
    required this.palette,
    super.repaint,
  });

  static const List<double> _stops = [0.0, 0.5, 0.78, 0.9, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    if (palette.spectrumBackground.a > 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = palette.spectrumBackground,
      );
    }
    switch (mode) {
      case VisualizerMode.bars:
        _paintBars(canvas, size);
        _paintBarBaseline(canvas, size);
      case VisualizerMode.oscilloscope:
        _paintScopeGrid(canvas, size);
        _paintOscilloscope(canvas, size);
    }
  }

  void _paintBars(Canvas canvas, Size size) {
    if (levels.isEmpty) return;
    final n = levels.length;
    const gap = 2.4;
    final barW = (size.width - gap * (n - 1)) / n;
    final baseY = size.height - 2;
    final maxH = size.height - 6;
    final shader = ui.Gradient.linear(
      Offset(0, baseY),
      Offset(0, baseY - maxH),
      palette.spectrumColors,
      _stops,
    );
    final paint = Paint()
      ..shader = shader
      ..isAntiAlias = true;

    if (style == VisualizerStyle.dots) {
      _paintDotBars(canvas, size, n, barW, gap, baseY, maxH, paint);
      return;
    }

    for (var i = 0; i < n; i++) {
      final x = i * (barW + gap);
      final lv = levels[i].clamp(0.0, 1.0);
      final h = math.max(2.0, lv * maxH);
      final rect = Rect.fromLTWH(x, baseY - h, barW, h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.0)),
        paint,
      );

      final pk = i < peaks.length ? peaks[i].clamp(0.0, 1.0) : 0.0;
      if (pk > 0.05) {
        final py = baseY - pk * maxH;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, py - 3.2, barW, 2.0),
            const Radius.circular(0.8),
          ),
          Paint()
            ..color = palette.spectrumPeak.withValues(
              alpha: playing ? 0.95 : 0.45,
            ),
        );
      }
    }
  }

  void _paintDotBars(
    Canvas canvas,
    Size size,
    int n,
    double barW,
    double gap,
    double baseY,
    double maxH,
    Paint litPaint,
  ) {
    const rows = 12;
    final rowH = maxH / rows;
    final radius = math.min(barW * 0.38, 1.9);
    final unlitPaint = Paint()
      ..color = palette.spectrumReflection
      ..isAntiAlias = true;
    final peakPaint = Paint()
      ..color = palette.spectrumPeak.withValues(alpha: playing ? 0.95 : 0.45)
      ..isAntiAlias = true;

    for (var i = 0; i < n; i++) {
      final cx = i * (barW + gap) + barW / 2;
      final lv = levels[i].clamp(0.0, 1.0);
      final litRows = (lv * rows).ceil().clamp(0, rows);
      for (var r = 0; r < rows; r++) {
        final cy = baseY - (r + 0.5) * rowH;
        canvas.drawCircle(
          Offset(cx, cy),
          radius,
          r < litRows ? litPaint : unlitPaint,
        );
      }
      final pk = i < peaks.length ? peaks[i].clamp(0.0, 1.0) : 0.0;
      if (pk > 0.05) {
        final py = baseY - pk * maxH;
        canvas.drawCircle(Offset(cx, py), radius * 1.15, peakPaint);
      }
    }
  }

  void _paintBarBaseline(Canvas canvas, Size size) {
    if (levels.isEmpty) return;
    final n = levels.length;
    const gap = 2.4;
    final barW = (size.width - gap * (n - 1)) / n;
    final baseY = size.height - 2;
    canvas.drawRect(
      Rect.fromLTWH(0, baseY, size.width, 1.5),
      Paint()..color = palette.spectrumBaseline,
    );
    final refl = Paint()..color = palette.spectrumReflection;
    for (var i = 0; i < n; i += 2) {
      final x = i * (barW + gap);
      canvas.drawRect(Rect.fromLTWH(x, baseY + 2.2, barW, 1.4), refl);
    }
  }

  void _paintScopeGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = palette.spectrumReflection
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    final midY = size.height / 2;
    canvas.drawRect(
      Rect.fromLTWH(0, midY - 0.75, size.width, 1.5),
      Paint()..color = palette.spectrumBaseline,
    );
  }

  void _paintOscilloscope(Canvas canvas, Size size) {
    final n = waveform.length;
    if (n < 2) return;
    final midY = size.height / 2;
    final amp = math.max(1.0, size.height / 2 - 5);
    final points = <Offset>[
      for (var i = 0; i < n; i++)
        Offset(
          size.width * i / (n - 1),
          midY - waveform[i].clamp(-1.0, 1.0) * amp,
        ),
    ];
    final gradient = ui.Gradient.linear(
      Offset.zero,
      Offset(size.width, 0),
      palette.spectrumColors,
      _stops,
    );

    if (style == VisualizerStyle.dots) {
      final dotPaint = Paint()
        ..shader = gradient
        ..isAntiAlias = true;
      final glowPaint = Paint()
        ..shader = gradient
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2)
        ..isAntiAlias = true;
      final step = math.max(1, n ~/ 48);
      for (var i = 0; i < n; i += step) {
        canvas.drawCircle(points[i], 2.1, glowPaint);
        canvas.drawCircle(points[i], 1.35, dotPaint);
      }
      return;
    }

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = gradient
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0)
        ..isAntiAlias = true,
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = gradient
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant VisualizerPainter old) {
    return old.mode != mode ||
        old.style != style ||
        old.playing != playing ||
        old.palette != palette ||
        !identical(old.levels, levels) ||
        !identical(old.peaks, peaks) ||
        !identical(old.waveform, waveform);
  }
}

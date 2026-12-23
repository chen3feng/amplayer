import 'dart:math' as math;
import 'dart:typed_data';

/// Holds the latest real FFT spectrum from the audio engine, mapped to
/// log-spaced visualizer bars in the range `0..1`.
///
/// When [live] is false the visualizer falls back to its simulated animation
/// (e.g. before the engine has emitted any data or in tests).
class SpectrumData {
  final int barCount;
  final Float32List targets;
  bool live = false;
  double sampleRate = 44100;

  static const double _fMin = 50.0;
  static const double _fMax = 16000.0;

  SpectrumData({this.barCount = 28}) : targets = Float32List(barCount);

  void reset() {
    live = false;
    targets.fillRange(0, barCount, 0);
  }

  /// Maps linear FFT magnitudes ([fft], `windowSize / 2` bins) to bars.
  void updateFromFft(Float32List fft) {
    if (fft.isEmpty) return;
    final bins = fft.length;
    final windowSize = bins * 2;
    final binHz = sampleRate / windowSize;
    const ratio = _fMax / _fMin;

    for (var i = 0; i < barCount; i++) {
      final fLow = _fMin * math.pow(ratio, i / barCount);
      final fHigh = _fMin * math.pow(ratio, (i + 1) / barCount);
      final lo = (fLow / binHz).floor().clamp(1, bins - 1).toInt();
      final hi = (fHigh / binHz).ceil().clamp(lo, bins - 1).toInt();
      var peak = 0.0;
      for (var k = lo; k <= hi; k++) {
        final v = fft[k];
        if (v.isFinite && v > peak) peak = v;
      }
      final x = barCount == 1 ? 0.0 : i / (barCount - 1);
      final tilt = 1.0 + 0.55 * x;
      final v = math.pow(peak, 0.85).toDouble() * 1.1 * tilt;
      targets[i] = v.clamp(0.0, 1.0).toDouble();
    }
    live = true;
  }
}

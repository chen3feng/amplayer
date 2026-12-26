import 'dart:math' as math;
import 'dart:typed_data';

/// Holds the latest real FFT spectrum and waveform from the audio engine.
///
/// [targets] are log-spaced visualizer bars in the range `0..1`, and
/// [waveform] is a normalised time-domain trace in `-1..1` for the
/// oscilloscope mode. When [live] is false the visualizer falls back to its
/// simulated animation (e.g. before the engine has emitted any data or in
/// tests).
class SpectrumData {
  /// Default number of waveform samples kept for the oscilloscope.
  static const int defaultWaveformCount = 96;

  final int barCount;
  final int waveformCount;
  final Float32List targets;
  final Float32List waveform;

  /// True once FFT magnitudes have been received from the engine.
  bool live = false;

  /// True once real time-domain samples have been received.
  bool waveformLive = false;

  double sampleRate = 44100;

  static const double _fMin = 50.0;
  static const double _fMax = 16000.0;

  /// Maximum automatic gain applied to quiet waveforms so the oscilloscope
  /// stays readable without amplifying silence noise into a full trace.
  static const double _maxWaveformGain = 4.0;

  SpectrumData({this.barCount = 28, this.waveformCount = defaultWaveformCount})
    : targets = Float32List(barCount),
      waveform = Float32List(waveformCount);

  void reset() {
    live = false;
    waveformLive = false;
    targets.fillRange(0, barCount, 0);
    waveform.fillRange(0, waveformCount, 0);
  }

  /// Maps linear FFT magnitudes ([fft], `windowSize / 2` bins) to bars.
  ///
  /// When [waveform] is supplied it is also stored for oscilloscope mode.
  void updateFromFft(Float32List fft, {Float32List? waveform}) {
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
    if (waveform != null) updateWaveform(waveform);
  }

  /// Resamples linear time-domain [samples] (`-1..1`) into [waveform],
  /// clamping values and applying a bounded auto-gain so the trace is visible.
  void updateWaveform(Float32List samples) {
    if (samples.isEmpty || waveformCount == 0) return;
    var peak = 0.0;
    for (var i = 0; i < waveformCount; i++) {
      final pos = waveformCount == 1
          ? 0.0
          : i * (samples.length - 1) / (waveformCount - 1);
      final lo = pos.floor().clamp(0, samples.length - 1);
      final hi = (lo + 1).clamp(0, samples.length - 1);
      final frac = pos - lo;
      final a = samples[lo];
      final b = samples[hi];
      final v =
          ((a.isFinite ? a : 0.0) * (1 - frac) + (b.isFinite ? b : 0.0) * frac)
              .clamp(-1.0, 1.0)
              .toDouble();
      waveform[i] = v;
      final abs = v.abs();
      if (abs > peak) peak = abs;
    }
    if (peak > 1e-4) {
      final gain = math.min(1.0 / peak, _maxWaveformGain);
      for (var i = 0; i < waveformCount; i++) {
        waveform[i] = (waveform[i] * gain).clamp(-1.0, 1.0).toDouble();
      }
    }
    waveformLive = true;
  }
}

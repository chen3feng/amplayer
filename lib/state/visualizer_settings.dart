/// Drawing mode for the main-display visualizer.
enum VisualizerMode {
  /// Classic log-spaced spectrum analyzer bars.
  bars,

  /// Time-domain waveform trace (oscilloscope).
  oscilloscope,
}

/// Rendering style applied within a [VisualizerMode].
enum VisualizerStyle {
  /// Solid gradient bars / continuous glowing trace.
  classic,

  /// Segmented LED-style bars with peak dots / dotted trace.
  dots,
}

extension VisualizerModeLabel on VisualizerMode {
  String get label => switch (this) {
    VisualizerMode.bars => 'Bars',
    VisualizerMode.oscilloscope => 'Oscilloscope',
  };
}

extension VisualizerStyleLabel on VisualizerStyle {
  String get label => switch (this) {
    VisualizerStyle.classic => 'Classic',
    VisualizerStyle.dots => 'Dots',
  };
}

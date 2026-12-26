import 'package:path/path.dart' as p;

/// Uppercase format label derived from a file path's extension, e.g. `MP3`.
String fmtFileFormat(String path) {
  final normalized = path.replaceAll('\\', '/');
  final ext = p
      .extension(normalized)
      .replaceFirst('.', '')
      .trim()
      .toUpperCase();
  if (ext.isEmpty) return '—';
  switch (ext) {
    case 'WAVE':
      return 'WAV';
    case 'OGA':
      return 'OGG';
    case 'AIF':
      return 'AIFF';
    default:
      return ext;
  }
}

/// Human-readable file size using binary units (KB / MB / GB).
String fmtFileSize(int bytes) {
  if (bytes < 0) bytes = 0;
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = value.toStringAsFixed(1);
  final trimmed = text.endsWith('.0')
      ? text.substring(0, text.length - 2)
      : text;
  return '$trimmed ${units[unit]}';
}

/// Sample rate in kHz, e.g. `44.1 kHz` or `48 kHz`.
String fmtSampleRate(int? hz) {
  if (hz == null || hz <= 0) return '—';
  var text = (hz / 1000).toStringAsFixed(3);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  return '$text kHz';
}

/// Channel layout label, e.g. `Mono`, `Stereo` or `6 channels`.
String fmtChannels(int? channels) {
  if (channels == null || channels <= 0) return '—';
  if (channels == 1) return 'Mono';
  if (channels == 2) return 'Stereo';
  return '$channels channels';
}

/// Bit depth label, e.g. `16-bit`.
String fmtBitDepth(int? bits) {
  if (bits == null || bits <= 0) return '—';
  return '$bits-bit';
}

/// Bitrate label, e.g. `320 kbps`.
String fmtBitrate(int? kbps) {
  if (kbps == null || kbps <= 0) return '—';
  return '$kbps kbps';
}

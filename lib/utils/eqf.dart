import 'dart:convert';
import 'dart:typed_data';

/// Winamp's binary `.eqf` preset library format.
///
/// The file starts with the 31-byte header `Winamp EQ library file v1.1`
/// followed by `1A 21 2D 2D` (Ctrl+Z, `!--`), then any number of presets. Each
/// preset is a 257-byte NUL-padded name followed by 11 bytes: the ten 60 Hz to
/// 16 kHz bands and the preamp. A stored byte is `64 - v`, where `v` runs from
/// 1 (bottom of the slider) to 64 (top); `v = 33` is 0 dB and the range is
/// ±12 dB, matching Winamp's own `winamp.q1` / `winamp.q2` files.
const String kEqfHeader = 'Winamp EQ library file v1.1\x1a!--';

const int _nameLen = 257;
const int _bandCount = 10;
const int _entryLen = _nameLen + _bandCount + 1;
const double _eqRangeDb = 12.0;
const int _flatValue = 33;
const double _steps = 31.0;

/// One equalizer preset read from or written to a `.eqf` file.
class EqfPreset {
  final String name;
  final List<double> bands;
  final double preamp;

  const EqfPreset(this.name, this.bands, this.preamp);
}

/// Converts a Winamp slider value (`v` in 1..64) to decibels.
double eqfValueToDb(int v) {
  final db = (v - _flatValue) * _eqRangeDb / _steps;
  return db.clamp(-_eqRangeDb, _eqRangeDb).toDouble();
}

/// Converts a stored `.eqf` byte (`64 - v`) to decibels.
double eqfByteToDb(int storedByte) => eqfValueToDb(64 - storedByte);

/// Converts decibels to the stored `.eqf` byte (`64 - v`).
int eqfDbToByte(double db) {
  final d = db.isFinite ? db : 0.0;
  final v = (d * _steps / _eqRangeDb).round() + _flatValue;
  return 64 - v.clamp(1, 64).toInt();
}

/// Parses every complete preset in a Winamp `.eqf` file.
///
/// Throws [FormatException] when [bytes] does not start with the `.eqf`
/// header. A partial trailing preset is ignored.
List<EqfPreset> parseEqf(List<int> bytes) {
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  final header = ascii.encode(kEqfHeader);
  if (data.length < header.length) {
    throw const FormatException('Not a Winamp EQ preset file');
  }
  for (var i = 0; i < header.length; i++) {
    if (data[i] != header[i]) {
      throw const FormatException('Not a Winamp EQ preset file');
    }
  }

  final presets = <EqfPreset>[];
  for (
    var off = header.length;
    off + _entryLen <= data.length;
    off += _entryLen
  ) {
    final nameBytes = data.sublist(off, off + _nameLen);
    final nul = nameBytes.indexOf(0);
    final rawName = nameBytes.sublist(0, nul >= 0 ? nul : _nameLen);
    String name;
    try {
      name = utf8.decode(rawName);
    } on FormatException {
      name = latin1.decode(rawName);
    }
    final bands = <double>[
      for (var i = 0; i < _bandCount; i++)
        eqfByteToDb(data[off + _nameLen + i]),
    ];
    final preamp = eqfByteToDb(data[off + _nameLen + _bandCount]);
    presets.add(EqfPreset(name, bands, preamp));
  }
  return presets;
}

/// Serializes [presets] as a Winamp `.eqf` library file.
Uint8List buildEqf(List<EqfPreset> presets) {
  final out = BytesBuilder(copy: false);
  out.add(ascii.encode(kEqfHeader));
  for (final preset in presets) {
    final nameBytes = _fittedNameBytes(preset.name);
    out.add(nameBytes);
    out.add(Uint8List(_nameLen - nameBytes.length));
    for (var i = 0; i < _bandCount; i++) {
      final db = i < preset.bands.length ? preset.bands[i] : 0.0;
      out.addByte(eqfDbToByte(db));
    }
    out.addByte(eqfDbToByte(preset.preamp));
  }
  return out.toBytes();
}

/// UTF-8 bytes for [name] cut to fit in the 256 bytes before the NUL
/// terminator, without splitting a character.
Uint8List _fittedNameBytes(String name) {
  final out = <int>[];
  for (final rune in name.runes) {
    final chunk = utf8.encode(String.fromCharCode(rune));
    if (out.length + chunk.length > _nameLen - 1) break;
    out.addAll(chunk);
  }
  return Uint8List.fromList(out);
}

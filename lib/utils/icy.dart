import 'dart:convert';
import 'dart:typed_data';

/// ICY / Shoutcast response headers relevant to stream playback.
class IcyHeaders {
  /// Distance in audio bytes between interleaved metadata blocks. Zero when
  /// the station does not send inline metadata.
  final int metaInt;
  final String? name;
  final String? genre;
  final int? bitrateKbps;
  final String? contentType;

  const IcyHeaders({
    this.metaInt = 0,
    this.name,
    this.genre,
    this.bitrateKbps,
    this.contentType,
  });

  bool get hasMetadata => metaInt > 0;

  /// Parses the headers case-insensitively (the `http` package lowercases
  /// header names, but tests and other callers may not).
  static IcyHeaders fromHttpHeaders(Map<String, String> headers) {
    String? get(String key) {
      final lower = key.toLowerCase();
      for (final entry in headers.entries) {
        if (entry.key.toLowerCase() == lower) return entry.value;
      }
      return null;
    }

    String? clean(String? value) {
      final t = value?.trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final metaInt = int.tryParse((get('icy-metaint') ?? '').trim()) ?? 0;
    var bitrate = int.tryParse((get('icy-br') ?? '').trim());
    if (bitrate != null && bitrate <= 0) bitrate = null;

    return IcyHeaders(
      metaInt: metaInt > 0 ? metaInt : 0,
      name: clean(get('icy-name')),
      genre: clean(get('icy-genre')),
      bitrateKbps: bitrate,
      contentType: clean(get('content-type')),
    );
  }
}

/// Now-playing information parsed from an ICY `StreamTitle` block.
class IcyMetadata {
  /// Song title, or the full `StreamTitle` when no `"Artist - "` prefix is
  /// present.
  final String title;
  final String artist;
  final String? streamUrl;

  /// The raw `StreamTitle` value as sent by the station.
  final String rawTitle;

  const IcyMetadata({
    required this.title,
    this.artist = '',
    this.streamUrl,
    this.rawTitle = '',
  });

  bool get isEmpty => title.trim().isEmpty && artist.trim().isEmpty;

  /// `"Artist - Title"`, or just the title when the artist is unknown.
  String get displayTitle => artist.isEmpty ? title : '$artist - $title';

  /// Splits a raw `StreamTitle` value into artist and title on the first
  /// `" - "` separator. Without a separator the whole value is the title.
  factory IcyMetadata.fromStreamTitle(String value, {String? streamUrl}) {
    final raw = value.trim();
    if (raw.isEmpty) {
      return IcyMetadata(title: '', streamUrl: streamUrl, rawTitle: raw);
    }
    final sep = raw.indexOf(' - ');
    if (sep > 0) {
      final artist = raw.substring(0, sep).trim();
      final title = raw.substring(sep + 3).trim();
      if (artist.isNotEmpty && title.isNotEmpty) {
        return IcyMetadata(
          title: title,
          artist: artist,
          streamUrl: streamUrl,
          rawTitle: raw,
        );
      }
    }
    return IcyMetadata(title: raw, streamUrl: streamUrl, rawTitle: raw);
  }
}

/// Parses one length-prefixed ICY metadata block (the `StreamTitle='...';`
/// payload, padded with NUL bytes). Returns null when the block carries no
/// usable title.
IcyMetadata? parseIcyMetadataBlock(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  var end = bytes.length;
  while (end > 0 && bytes[end - 1] == 0) {
    end--;
  }
  if (end == 0) return null;

  final slice = Uint8List.sublistView(bytes, 0, end);
  String text;
  try {
    text = utf8.decode(slice);
  } catch (_) {
    text = latin1.decode(slice);
  }
  text = text.replaceAll('\u0000', '');

  String? field(String key) {
    final match = RegExp(
      "$key='([^']*)'",
      caseSensitive: false,
    ).firstMatch(text);
    return match?.group(1);
  }

  final rawTitle = field('StreamTitle')?.trim() ?? '';
  final rawUrl = field('StreamUrl')?.trim();
  if (rawTitle.isEmpty) return null;
  return IcyMetadata.fromStreamTitle(
    rawTitle,
    streamUrl: (rawUrl == null || rawUrl.isEmpty) ? null : rawUrl,
  );
}

/// Result of feeding bytes through an [IcyMetadataStripper].
class IcyChunkResult {
  /// Audio bytes with all interleaved metadata removed.
  final Uint8List audio;

  /// Metadata blocks that completed while processing this chunk.
  final List<IcyMetadata> metadata;

  const IcyChunkResult(this.audio, this.metadata);
}

enum _IcyPhase { audio, metaLength, metadata }

/// Removes ICY metadata interleaved every `metaInt` audio bytes from a live
/// stream, emitting clean audio and parsed metadata.
///
/// Handles arbitrary chunk boundaries, including a metadata block split across
/// multiple network chunks. When [metaInt] is zero (or negative) all bytes are
/// passed through untouched.
class IcyMetadataStripper {
  final int _metaInt;
  int _audioRemaining;
  _IcyPhase _phase = _IcyPhase.audio;
  int _metaBytesRemaining = 0;
  final BytesBuilder _meta = BytesBuilder(copy: false);

  IcyMetadataStripper({required int metaInt})
    : _metaInt = metaInt > 0 ? metaInt : 0,
      _audioRemaining = metaInt > 0 ? metaInt : 0;

  /// Whether metadata blocks are being stripped from the stream.
  bool get hasMetadata => _metaInt > 0;

  IcyChunkResult add(List<int> chunk) {
    if (_metaInt <= 0) {
      final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      return IcyChunkResult(bytes, const []);
    }
    final out = BytesBuilder(copy: false);
    final metadata = <IcyMetadata>[];
    var i = 0;
    while (i < chunk.length) {
      switch (_phase) {
        case _IcyPhase.audio:
          final available = chunk.length - i;
          final take = _audioRemaining < available
              ? _audioRemaining
              : available;
          out.add(chunk.sublist(i, i + take));
          i += take;
          _audioRemaining -= take;
          if (_audioRemaining == 0) _phase = _IcyPhase.metaLength;
          break;
        case _IcyPhase.metaLength:
          final length = chunk[i] * 16;
          i++;
          if (length == 0) {
            _phase = _IcyPhase.audio;
            _audioRemaining = _metaInt;
          } else {
            _metaBytesRemaining = length;
            _meta.clear();
            _phase = _IcyPhase.metadata;
          }
          break;
        case _IcyPhase.metadata:
          final available = chunk.length - i;
          final take = _metaBytesRemaining < available
              ? _metaBytesRemaining
              : available;
          _meta.add(chunk.sublist(i, i + take));
          i += take;
          _metaBytesRemaining -= take;
          if (_metaBytesRemaining == 0) {
            final parsed = parseIcyMetadataBlock(_meta.takeBytes());
            if (parsed != null) metadata.add(parsed);
            _phase = _IcyPhase.audio;
            _audioRemaining = _metaInt;
          }
          break;
      }
    }
    return IcyChunkResult(out.takeBytes(), metadata);
  }
}

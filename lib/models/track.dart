import 'package:path/path.dart' as p;

import '../utils/gapless.dart';
import '../utils/text_encoding.dart';

/// Metadata read from an audio file's tags and stream headers.
class TrackMetadata {
  final String? title;
  final String? artist;
  final String? album;
  final String? genre;
  final int? year;
  final int? bitrate; // kbps
  final int? sampleRate; // Hz
  final int? channels;
  final int? bitDepth;
  final Duration? duration;
  final GaplessInfo? gapless;
  final double? replayGainTrackDb;
  final double? replayGainTrackPeak;
  final double? replayGainAlbumDb;
  final double? replayGainAlbumPeak;

  const TrackMetadata({
    this.title,
    this.artist,
    this.album,
    this.genre,
    this.year,
    this.bitrate,
    this.sampleRate,
    this.channels,
    this.bitDepth,
    this.duration,
    this.gapless,
    this.replayGainTrackDb,
    this.replayGainTrackPeak,
    this.replayGainAlbumDb,
    this.replayGainAlbumPeak,
  });

  bool get isEmpty =>
      title == null &&
      artist == null &&
      album == null &&
      genre == null &&
      year == null &&
      bitrate == null &&
      sampleRate == null &&
      channels == null &&
      bitDepth == null &&
      duration == null &&
      gapless == null &&
      replayGainTrackDb == null &&
      replayGainTrackPeak == null &&
      replayGainAlbumDb == null &&
      replayGainAlbumPeak == null;
}

/// A single entry in the playlist.
class Track {
  final String id;
  String title;
  String artist;
  final String path;
  final bool isAsset;
  Duration? duration;

  String? album;
  String? genre;
  int? year;
  int? bitrate; // kbps
  int? sampleRate; // Hz
  int? channels;
  int? bitDepth;
  double? replayGainTrackDb;
  double? replayGainTrackPeak;
  double? replayGainAlbumDb;
  double? replayGainAlbumPeak;

  /// Encoder delay/padding metadata used to trim MP3 padding and align
  /// gapless track transitions.
  GaplessInfo? gapless;

  Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.path,
    this.isAsset = false,
    this.duration,
    this.album,
    this.genre,
    this.year,
    this.bitrate,
    this.sampleRate,
    this.channels,
    this.bitDepth,
    this.gapless,
    this.replayGainTrackDb,
    this.replayGainTrackPeak,
    this.replayGainAlbumDb,
    this.replayGainAlbumPeak,
  });

  String get displayTitle {
    if (artist.isEmpty || artist == 'Unknown Artist') return title;
    return '$artist - $title';
  }

  /// Applies probed metadata, keeping filename-derived values as fallback.
  void applyMetadata(TrackMetadata m) {
    final t = m.title?.trim();
    if (t != null && t.isNotEmpty) title = t;
    final a = m.artist?.trim();
    if (a != null && a.isNotEmpty) artist = a;
    final al = m.album?.trim();
    if (al != null && al.isNotEmpty) album = al;
    final g = m.genre?.trim();
    if (g != null && g.isNotEmpty) genre = g;
    if (m.year != null) year = m.year;
    if (m.bitrate != null && m.bitrate! > 0) bitrate = m.bitrate;
    if (m.sampleRate != null && m.sampleRate! > 0) sampleRate = m.sampleRate;
    if (m.channels != null && m.channels! > 0) channels = m.channels;
    if (m.bitDepth != null && m.bitDepth! > 0) bitDepth = m.bitDepth;
    if (m.gapless != null) gapless = m.gapless;
    if (m.duration != null && m.duration! > Duration.zero) duration = m.duration;
    final trackGain = m.replayGainTrackDb;
    if (trackGain != null && trackGain.isFinite) {
      replayGainTrackDb = trackGain;
    }
    final trackPeak = m.replayGainTrackPeak;
    if (trackPeak != null && trackPeak.isFinite && trackPeak > 0) {
      replayGainTrackPeak = trackPeak;
    }
    final albumGain = m.replayGainAlbumDb;
    if (albumGain != null && albumGain.isFinite) {
      replayGainAlbumDb = albumGain;
    }
    final albumPeak = m.replayGainAlbumPeak;
    if (albumPeak != null && albumPeak.isFinite && albumPeak > 0) {
      replayGainAlbumPeak = albumPeak;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'path': path,
        'isAsset': isAsset,
        'durationMs': duration?.inMilliseconds,
        if (album != null) 'album': album,
        if (genre != null) 'genre': genre,
        if (year != null) 'year': year,
        if (bitrate != null) 'bitrate': bitrate,
        if (sampleRate != null) 'sampleRate': sampleRate,
        if (channels != null) 'channels': channels,
        if (bitDepth != null) 'bitDepth': bitDepth,
        if (gapless != null) 'gapless': gapless!.toJson(),
        if (replayGainTrackDb != null) 'replayGainTrackDb': replayGainTrackDb,
        if (replayGainTrackPeak != null)
          'replayGainTrackPeak': replayGainTrackPeak,
        if (replayGainAlbumDb != null) 'replayGainAlbumDb': replayGainAlbumDb,
        if (replayGainAlbumPeak != null)
          'replayGainAlbumPeak': replayGainAlbumPeak,
      };

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: repairLegacyText(json['title'] as String? ?? 'Unknown'),
      artist: repairLegacyText(json['artist'] as String? ?? 'Unknown Artist'),
      path: json['path'] as String? ?? '',
      isAsset: json['isAsset'] as bool? ?? false,
      duration: json['durationMs'] == null
          ? null
          : Duration(milliseconds: json['durationMs'] as int),
      album: repairLegacyTextOrNull(json['album'] as String?),
      genre: repairLegacyTextOrNull(json['genre'] as String?),
      year: json['year'] as int?,
      bitrate: json['bitrate'] as int?,
      sampleRate: json['sampleRate'] as int?,
      channels: json['channels'] as int?,
      bitDepth: json['bitDepth'] as int?,
      gapless: GaplessInfo.fromJson(json['gapless']),
      replayGainTrackDb: (json['replayGainTrackDb'] as num?)?.toDouble(),
      replayGainTrackPeak: (json['replayGainTrackPeak'] as num?)?.toDouble(),
      replayGainAlbumDb: (json['replayGainAlbumDb'] as num?)?.toDouble(),
      replayGainAlbumPeak: (json['replayGainAlbumPeak'] as num?)?.toDouble(),
    );
  }

  /// Built-in demo track so the player makes sound on first launch.
  factory Track.demo() => Track(
        id: 'demo',
        title: 'Retro Synth Demo',
        artist: 'amplayer',
        path: 'assets/demo_retro.wav',
        isAsset: true,
        duration: const Duration(seconds: 12),
        album: 'amplayer Demos',
        genre: 'Synthwave',
        year: 2026,
        bitrate: 352,
        sampleRate: 22050,
        channels: 1,
        bitDepth: 16,
      );

  /// Derives artist / title from a file name such as "Artist - Title.mp3".
  ///
  /// Optional [title] (from an M3U `#EXTINF` / PLS `TitleN` entry) and
  /// [duration] override the filename-derived title and fill the duration.
  factory Track.fromPath(String path, {String? title, Duration? duration}) {
    final base = repairLegacyText(
      p.basenameWithoutExtension(path.replaceAll('\\', '/')),
    );
    var name = base
        .replaceFirst(RegExp(r'^\d{1,3}\s*[.\-–)]\s*'), '')
        .replaceAll('_', ' ')
        .trim();
    if (name.isEmpty) name = base;

    var artist = 'Unknown Artist';
    var trackTitle = name;
    final parts = name.split(' - ');
    if (parts.length >= 2) {
      artist = parts.first.trim();
      trackTitle = parts.sublist(1).join(' - ').trim();
    }
    final entryTitle = title?.trim();
    if (entryTitle != null && entryTitle.isNotEmpty) {
      final entryParts = entryTitle.split(' - ');
      if (entryParts.length >= 2) {
        artist = entryParts.first.trim();
        trackTitle = entryParts.sublist(1).join(' - ').trim();
      } else {
        trackTitle = entryTitle;
      }
    }
    return Track(
      id: '${DateTime.now().microsecondsSinceEpoch}_${path.hashCode}',
      title: trackTitle,
      artist: artist,
      path: path,
      duration: duration != null && duration > Duration.zero ? duration : null,
    );
  }
}

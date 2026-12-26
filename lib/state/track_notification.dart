import '../models/track.dart';

/// Transient "now playing" information shown when the track changes.
///
/// [sequence] increases on every new notice so the overlay can tell a fresh
/// track apart from a rebuild of the same one.
class TrackNotification {
  final int sequence;
  final String trackId;
  final String title;
  final String artist;
  final String album;
  final String path;
  final bool isAsset;

  const TrackNotification({
    required this.sequence,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.album,
    required this.path,
    required this.isAsset,
  });

  factory TrackNotification.fromTrack(int sequence, Track track) {
    return TrackNotification(
      sequence: sequence,
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album ?? '',
      path: track.path,
      isAsset: track.isAsset,
    );
  }

  /// Artist line, hiding the placeholder used for untagged files.
  String get displayArtist {
    final a = artist.trim();
    if (a.isEmpty || a == 'Unknown Artist') return '';
    return a;
  }

  String get displayAlbum => album.trim();
}

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;

/// Common sidecar cover-art file names, checked in order next to a track.
const List<String> artworkFileNames = [
  'cover.jpg',
  'cover.jpeg',
  'cover.png',
  'folder.jpg',
  'folder.jpeg',
  'folder.png',
  'front.jpg',
  'front.jpeg',
  'front.png',
  'album.jpg',
  'album.jpeg',
  'album.png',
  'artwork.jpg',
  'artwork.png',
];

/// Loads cover art for the audio file at [trackPath], if available.
///
/// Checks sidecar images in the track's folder first, then falls back to an
/// embedded picture tag. Returns null when no artwork exists or it cannot be
/// decoded; never throws.
Future<Uint8List?> loadTrackArtwork(
  String trackPath, {
  bool allowEmbedded = true,
}) async {
  if (trackPath.isEmpty) return null;
  try {
    final file = File(trackPath);
    if (!file.existsSync()) return null;
    final dir = file.parent;
    for (final name in artworkFileNames) {
      final candidate = File(p.join(dir.path, name));
      if (!candidate.existsSync()) continue;
      try {
        final bytes = await candidate.readAsBytes();
        if (bytes.isNotEmpty) return bytes;
      } catch (_) {
        // Unreadable sidecar: try the next one.
      }
    }
    if (!allowEmbedded) return null;
    return await Isolate.run(() => _readEmbeddedArtwork(file.path));
  } catch (_) {
    return null;
  }
}

Uint8List? _readEmbeddedArtwork(String path) {
  try {
    final meta = readMetadata(File(path), getImage: true);
    for (final picture in meta.pictures) {
      if (picture.bytes.isNotEmpty) return picture.bytes;
    }
  } catch (_) {
    // Malformed or unsupported tag: no artwork.
  }
  return null;
}

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../skin.dart';
import '../state/player_controller.dart';
import '../utils/format.dart';
import '../utils/playlist_io.dart';
import '../utils/text_encoding.dart';
import 'skin_icons.dart';
import 'skin_widgets.dart';

/// Opens the native file picker and returns selected audio file paths.
Future<List<String>> pickAudioFiles() async {
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Select audio files',
      type: FileType.audio,
    );
    return [
      for (final f in files)
        if (f.path != null && f.path!.isNotEmpty) f.path!,
    ];
  } catch (_) {
    return const [];
  }
}

/// "Add" button: appends picked files to the playlist.
Future<void> addFilesToPlaylist(
    BuildContext context, PlayerController c) async {
  final paths = await pickAudioFiles();
  if (paths.isEmpty) return;
  c.addFiles(paths);
}

/// "Eject" button: appends picked files and starts playing the first one.
Future<void> ejectPickFiles(BuildContext context, PlayerController c) async {
  final paths = await pickAudioFiles();
  if (paths.isEmpty) return;
  final before = c.playlist.length;
  c.addFiles(paths);
  if (c.playlist.length > before) {
    final first = paths.first;
    final idx = c.playlist.indexWhere((t) => !t.isAsset && t.path == first);
    if (idx >= 0) await c.playIndex(idx);
  }
}

/// Opens a file picker and imports an M3U / M3U8 / PLS playlist, appending
/// the files that exist on disk to the current playlist.
Future<void> importPlaylistFile(PlayerController c) async {
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Import playlist (M3U / PLS)',
      type: FileType.any,
    );
    if (files.isEmpty) return;
    final f = files.first;
    final path = f.path;
    if (path == null || path.isEmpty) return;
    final content = decodeLegacyBytes(await File(path).readAsBytes());
    final paths = parsePlaylistContent(
      content,
      baseDir: p.dirname(path),
      fileName: f.name,
    );
    final existing = [
      for (final e in paths)
        if (File(e).existsSync()) e,
    ];
    if (existing.isNotEmpty) c.addFiles(existing);
  } catch (e) {
    debugPrint('Import playlist error: $e');
  }
}

/// Saves the current playlist as an extended M3U (or PLS) file.
Future<void> exportPlaylistFile(PlayerController c, {bool pls = false}) async {
  try {
    if (c.playlist.isEmpty) return;
    final content = pls ? buildPls(c.playlist) : buildM3u(c.playlist);
    final base = c.playlistName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName = '${base.isEmpty ? 'playlist' : base}.${pls ? 'pls' : 'm3u'}';
    await FilePicker.saveFile(
      dialogTitle: 'Export playlist',
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: pls ? 'audio/x-scpls' : 'audio/x-mpegurl',
    );
  } catch (e) {
    debugPrint('Export playlist error: $e');
  }
}

/// Exits the app on desktop, or closes the activity on Android.
void exitApp() {
  if (Platform.isAndroid) {
    SystemNavigator.pop();
  } else {
    exit(0);
  }
}

/// Skinned Media Library dialog listing all tracks in the playlist.
Future<void> showMediaLibrary(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => AnimatedBuilder(
      animation: c,
      builder: (ctx, _) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 520),
          child: WinampWindow(
            title: 'MEDIA LIBRARY',
            showGrip: true,
            leading: [
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: SkinButton(
                  width: 26,
                  height: 26,
                  child: SkinIcon(SkinIconType.window, size: 14),
                ),
              ),
            ],
            trailing: [
              titleButton(
                SkinIconType.close,
                () => Navigator.of(ctx).pop(),
                tooltip: 'Close',
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    constraints: const BoxConstraints(maxHeight: 280),
                    decoration: insetDecoration(
                      color: const Color(0xFF060808),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: c.playlist.isEmpty
                        ? const SizedBox(
                            height: 80,
                            child: Center(
                              child: Text(
                                'Library is empty',
                                style: TextStyle(
                                  fontFamily: 'BarlowSemiCondensed',
                                  fontSize: 16,
                                  color: Skin.textDim,
                                ),
                              ),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            itemExtent: 32,
                            itemCount: c.playlist.length,
                            itemBuilder: (_, i) {
                              final t = c.playlist[i];
                              final isCur = i == c.currentIndex;
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  c.playIndex(i);
                                  Navigator.of(ctx).pop();
                                },
                                child: Container(
                                  color: isCur
                                      ? const Color(0x332F55FF)
                                      : Colors.transparent,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        child: Text(
                                          '${i + 1}.',
                                          style: TextStyle(
                                            fontFamily: 'BarlowSemiCondensed',
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: isCur
                                                ? Skin.gold
                                                : Skin.textDim,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          t.displayTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'BarlowSemiCondensed',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: isCur
                                                ? Colors.white
                                                : Skin.textLight,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        fmtDuration(t.duration),
                                        style: const TextStyle(
                                          fontFamily: 'BarlowSemiCondensed',
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: Skin.textDim,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SkinButton(
                        width: 96,
                        height: 30,
                        onTap: () => addFilesToPlaylist(ctx, c),
                        child: Text('Add Files', style: SkinText.button(14)),
                      ),
                      const Spacer(),
                      Text(
                        '${c.playlist.length} TRACKS',
                        style: SkinText.white(15),
                      ),
                      const Spacer(),
                      SkinButton(
                        width: 80,
                        height: 30,
                        onTap: () => Navigator.of(ctx).pop(),
                        child: Text('Close', style: SkinText.button(14)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Skinned About dialog.
Future<void> showAbout(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: WinampWindow(
          title: 'ABOUT',
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(ctx).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SkinIcon(SkinIconType.bolt, size: 56),
                const SizedBox(height: 8),
                Text(
                  'AMPLAYER',
                  style: SkinText.title(20).copyWith(color: Skin.textDark, shadows: const []),
                ),
                const SizedBox(height: 4),
                const Text(
                  'A Winamp3-inspired player, remastered in Flutter',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'BarlowSemiCondensed',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Skin.textDark,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: insetDecoration(color: const Color(0xFF07090A)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: const Text(
                    'macOS  •  Windows  •  Linux  •  Android\nVersion 0.1.0',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Skin.teal,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SkinButton(
                  width: 100,
                  height: 30,
                  onTap: () => Navigator.of(ctx).pop(),
                  child: Text('Close', style: SkinText.button(14)),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

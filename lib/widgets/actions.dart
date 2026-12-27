import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/track.dart';
import '../skin.dart';
import '../skin_loader.dart';
import '../state/player_controller.dart';
import '../utils/eqf.dart';
import '../utils/file_info.dart';
import '../utils/format.dart';
import '../utils/history_store.dart';
import '../utils/playlist_io.dart';
import '../utils/stream_url.dart';
import '../utils/text_encoding.dart';
import 'skin_icons.dart';
import 'skin_widgets.dart';

/// Opens the native file picker and returns selected audio file paths.
Future<List<String>> pickAudioFiles() async {
  try {
    // Desktop audio filters omit several formats we play (M4A/M4B, FLAC, Opus,
    // AIFF, ...), so use an explicit list there. On mobile keep the platform's
    // audio/* picker, which already includes audiobooks and lossless formats.
    final desktop = Platform.isMacOS || Platform.isWindows || Platform.isLinux;
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Select audio files',
      type: desktop ? FileType.custom : FileType.audio,
      allowedExtensions: desktop
          ? [for (final ext in _audioExtensions) ext.substring(1)]
          : null,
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
  BuildContext context,
  PlayerController c,
) async {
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
    final entries = parsePlaylistEntries(
      content,
      baseDir: p.dirname(path),
      fileName: f.name,
    );
    final existing = [
      for (final e in entries)
        if (isPlaylistEntryAvailable(e)) e,
    ];
    if (existing.isNotEmpty) c.addEntries(existing);
  } catch (e) {
    debugPrint('Import playlist error: $e');
  }
}

/// Opens a playlist file (M3U / PLS), replacing the current playlist after
/// confirmation when it is not empty.
Future<void> openPlaylistFile(BuildContext context, PlayerController c) async {
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Open playlist (M3U / PLS)',
      type: FileType.any,
    );
    if (files.isEmpty) return;
    final f = files.first;
    final path = f.path;
    if (path == null || path.isEmpty) return;
    final content = decodeLegacyBytes(await File(path).readAsBytes());
    final entries = parsePlaylistEntries(
      content,
      baseDir: p.dirname(path),
      fileName: f.name,
    );
    final existing = [
      for (final e in entries)
        if (isPlaylistEntryAvailable(e)) e,
    ];
    if (existing.isEmpty) return;
    if (!context.mounted) return;
    if (c.playlist.isNotEmpty) {
      final ok = await showSkinConfirmDialog(
        context,
        title: 'OPEN PLAYLIST',
        message:
            'Replace the current playlist (${c.playlist.length} '
            '${c.playlist.length == 1 ? 'track' : 'tracks'}) with '
            '${existing.length} '
            '${existing.length == 1 ? 'track' : 'tracks'}?',
        confirmLabel: 'Replace',
      );
      if (!ok) return;
    }
    c.clearPlaylist();
    c.addEntries(existing);
  } catch (e) {
    debugPrint('Open playlist error: $e');
  }
}

/// Opens a classic Winamp `.wsz` skin and applies its `pledit.txt` /
/// `viscolor.txt` colours to the vector skin. Malformed files show an error
/// dialog instead of throwing.
Future<void> openWszSkin(BuildContext context, PlayerController c) async {
  final PlatformFile picked;
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Open Winamp skin (.wsz)',
      type: FileType.any,
    );
    if (files.isEmpty) return;
    picked = files.first;
  } catch (e) {
    debugPrint('Open skin picker error: $e');
    return;
  }
  final path = picked.path;
  final Uint8List bytes;
  try {
    bytes = await picked.readAsBytes();
  } catch (e) {
    if (context.mounted) {
      await showMessageDialog(
        context,
        title: 'SKIN ERROR',
        message: 'Unable to read the selected skin file: $e',
      );
    }
    return;
  }
  final skinPath = (path != null && path.isNotEmpty) ? path : picked.name;
  try {
    final skin = parseWszSkin(bytes, path: skinPath);
    c.setWszSkin(skin);
  } on SkinFormatException catch (e) {
    if (context.mounted) {
      await showMessageDialog(context, title: 'SKIN ERROR', message: e.message);
    }
  } catch (e) {
    if (context.mounted) {
      await showMessageDialog(
        context,
        title: 'SKIN ERROR',
        message: 'Unable to load the skin: $e',
      );
    }
  }
}

/// Saves the current playlist as an extended M3U (or PLS) file.
///
/// Entries on the same drive / root as the chosen file are written relative
/// to it; others stay absolute.
Future<void> exportPlaylistFile(PlayerController c, {bool pls = false}) async {
  try {
    if (c.playlist.isEmpty) return;
    final content = pls ? buildPls(c.playlist) : buildM3u(c.playlist);
    final base = c.playlistName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName =
        '${base.isEmpty ? 'playlist' : base}.${pls ? 'pls' : 'm3u'}';
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Export playlist',
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: pls ? 'audio/x-scpls' : 'audio/x-mpegurl',
    );
    if (uri == null || uri.scheme != 'file') return;
    // Rewrite the saved file with paths relative to its directory. The first
    // write is required because the destination is only known after the save
    // dialog closes.
    final savedPath = uri.toFilePath();
    final relativeContent = pls
        ? buildPls(c.playlist, baseDir: p.dirname(savedPath))
        : buildM3u(c.playlist, baseDir: p.dirname(savedPath));
    try {
      await File(savedPath).writeAsString(relativeContent);
    } catch (e) {
      debugPrint('Relative playlist rewrite error: $e');
    }
  } catch (e) {
    debugPrint('Export playlist error: $e');
  }
}

/// Skin-styled confirmation dialog. Returns true when the confirm button (or
/// the only button when [cancelLabel] is null) is chosen.
Future<bool> showSkinConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'OK',
  String? cancelLabel = 'Cancel',
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: WinampWindow(
          title: title,
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(ctx).pop(false),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'BarlowSemiCondensed',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Skin.textLight,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (cancelLabel != null) ...[
                      SkinButton(
                        width: 92,
                        height: 30,
                        onTap: () => Navigator.of(ctx).pop(false),
                        child: Text(cancelLabel, style: SkinText.button(14)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    SkinButton(
                      width: 92,
                      height: 30,
                      onTap: () => Navigator.of(ctx).pop(true),
                      child: Text(confirmLabel, style: SkinText.button(14)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return result ?? false;
}

/// Removes playlist entries whose local files no longer exist, after asking
/// for confirmation with the number of missing files.
Future<void> removeMissingFilesAction(
  BuildContext context,
  PlayerController c,
) async {
  final count = c.missingFileIndices().length;
  if (count == 0) {
    await showSkinConfirmDialog(
      context,
      title: 'REMOVE MISSING FILES',
      message: 'No missing files were found.',
      confirmLabel: 'OK',
      cancelLabel: null,
    );
    return;
  }
  final ok = await showSkinConfirmDialog(
    context,
    title: 'REMOVE MISSING FILES',
    message:
        'Remove $count missing ${count == 1 ? 'file' : 'files'} '
        'from the playlist?',
    confirmLabel: 'Remove',
  );
  if (ok) c.removeMissingFiles();
}

/// Clears the current playlist (confirming first when it is not empty).
Future<void> newPlaylistAction(BuildContext context, PlayerController c) async {
  if (c.playlist.isNotEmpty) {
    final ok = await showSkinConfirmDialog(
      context,
      title: 'NEW PLAYLIST',
      message:
          'Clear the current playlist '
          '(${c.playlist.length} ${c.playlist.length == 1 ? 'track' : 'tracks'})?',
      confirmLabel: 'Clear',
    );
    if (!ok) return;
  }
  c.clearPlaylist();
}

/// Crops the playlist to the selected entries, after confirmation.
Future<void> cropPlaylistAction(
  BuildContext context,
  PlayerController c,
) async {
  final selectedCount = c.selected
      .where((i) => i >= 0 && i < c.playlist.length)
      .length;
  if (selectedCount == 0 || c.playlist.isEmpty) return;
  if (selectedCount >= c.playlist.length) return;
  final removeCount = c.playlist.length - selectedCount;
  final ok = await showSkinConfirmDialog(
    context,
    title: 'CROP PLAYLIST',
    message:
        'Keep $selectedCount selected '
        '${selectedCount == 1 ? 'track' : 'tracks'} and remove '
        '$removeCount ${removeCount == 1 ? 'track' : 'tracks'}?',
    confirmLabel: 'Crop',
  );
  if (ok) c.cropToSelected();
}

/// Imports a Winamp `.eqf` preset file and applies its first preset.
Future<void> importEqfFile(BuildContext context, PlayerController c) async {
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Import EQ preset (.eqf)',
      type: FileType.any,
    );
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path == null || path.isEmpty) return;
    final bytes = await File(path).readAsBytes();
    final presets = parseEqf(bytes);
    if (presets.isEmpty) {
      if (context.mounted) {
        await showMessageDialog(
          context,
          title: 'EQ PRESET',
          message: 'The file contains no presets.',
        );
      }
      return;
    }
    var preset = presets.first;
    if (preset.name.trim().isEmpty) {
      preset = EqfPreset(
        p.basenameWithoutExtension(path),
        preset.bands,
        preset.preamp,
      );
    }
    c.applyEqfPreset(preset);
  } catch (e) {
    debugPrint('Import EQ preset error: $e');
    if (context.mounted) {
      await showMessageDialog(
        context,
        title: 'EQ PRESET',
        message: 'Cannot load this .eqf file.',
      );
    }
  }
}

/// Exports the current equalizer bands and preamp as a Winamp `.eqf` file.
Future<void> exportEqfFile(PlayerController c) async {
  try {
    final name = c.eqPresetName.trim().isEmpty
        ? 'Custom'
        : c.eqPresetName.trim();
    final safe = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final bytes = buildEqf([
      EqfPreset(name, List<double>.from(c.eqBands), c.preamp),
    ]);
    await FilePicker.saveFile(
      dialogTitle: 'Export EQ preset',
      fileName: '${safe.isEmpty ? 'preset' : safe}.eqf',
      bytes: bytes,
      mimeType: 'application/octet-stream',
    );
  } catch (e) {
    debugPrint('Export EQ preset error: $e');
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
                    decoration: insetDecoration(color: Skin.insetFill),
                    clipBehavior: Clip.antiAlias,
                    child: c.playlist.isEmpty
                        ? SizedBox(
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
                                      ? Skin.selectionOverlay
                                      : Colors.transparent,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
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
                                                ? Skin.selectionText
                                                : Skin.textLight,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        fmtDuration(t.duration),
                                        style: TextStyle(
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

/// Skinned read-only "File info" dialog (Winamp Alt+3).
Future<void> showFileInfoDialog(BuildContext context, PlayerController c) {
  final track = c.currentTrack;
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _FileInfoDialog(track: track),
  );
}

String _orDash(String? s) {
  final v = s?.trim();
  return (v == null || v.isEmpty) ? '—' : v;
}

class _FileInfoDialog extends StatefulWidget {
  final Track? track;

  const _FileInfoDialog({required this.track});

  @override
  State<_FileInfoDialog> createState() => _FileInfoDialogState();
}

class _FileInfoDialogState extends State<_FileInfoDialog> {
  Future<int?>? _sizeFuture;

  @override
  void initState() {
    super.initState();
    final t = widget.track;
    _sizeFuture = t == null ? null : _probeFileSize(t);
  }

  Future<int?> _probeFileSize(Track t) async {
    try {
      if (t.isAsset) {
        final data = await rootBundle.load(t.path);
        return data.lengthInBytes;
      }
      final file = File(t.path);
      if (!await file.exists()) return null;
      return await file.length();
    } catch (_) {
      return null;
    }
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'BarlowSemiCondensed',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Skin.textDim,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'BarlowSemiCondensed',
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Skin.textLight,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
        child: WinampWindow(
          title: 'FILE INFO',
          showGrip: true,
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(context).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  constraints: const BoxConstraints(maxHeight: 440),
                  decoration: insetDecoration(color: Skin.insetFill),
                  clipBehavior: Clip.antiAlias,
                  child: t == null
                      ? SizedBox(
                          height: 80,
                          child: Center(
                            child: Text(
                              'No track loaded',
                              style: TextStyle(
                                fontFamily: 'BarlowSemiCondensed',
                                fontSize: 16,
                                color: Skin.textDim,
                              ),
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _row('Title', _orDash(t.title)),
                              _row('Artist', _orDash(t.artist)),
                              _row('Album', _orDash(t.album)),
                              _row('Genre', _orDash(t.genre)),
                              _row('Year', t.year?.toString() ?? '—'),
                              _row('Format', fmtFileFormat(t.path)),
                              _row('Bitrate', fmtBitrate(t.bitrate)),
                              _row('Sample rate', fmtSampleRate(t.sampleRate)),
                              _row('Channels', fmtChannels(t.channels)),
                              _row('Bit depth', fmtBitDepth(t.bitDepth)),
                              _row(
                                'Duration',
                                (t.duration == null ||
                                        t.duration! <= Duration.zero)
                                    ? '—'
                                    : fmtDuration(t.duration),
                              ),
                              FutureBuilder<int?>(
                                future: _sizeFuture,
                                builder: (_, snap) => _row(
                                  'File size',
                                  snap.hasData ? fmtFileSize(snap.data!) : '—',
                                ),
                              ),
                              _row('Path', _orDash(t.path)),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                SkinButton(
                  width: 80,
                  height: 30,
                  onTap: () => Navigator.of(context).pop(),
                  child: Text('Close', style: SkinText.button(14)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small skin-styled message dialog used for EQ import errors.
Future<void> showMessageDialog(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: WinampWindow(
          title: title,
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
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
                Container(
                  width: double.infinity,
                  decoration: insetDecoration(color: Skin.insetFill),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  child: Text(
                    message,
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Skin.textLight,
                      height: 1.3,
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

/// Skinned dialog that saves the current EQ settings as a named user preset.
Future<void> showSaveEqPresetDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _SaveEqPresetDialog(c: c),
  );
}

class _SaveEqPresetDialog extends StatefulWidget {
  final PlayerController c;

  const _SaveEqPresetDialog({required this.c});

  @override
  State<_SaveEqPresetDialog> createState() => _SaveEqPresetDialogState();
}

class _SaveEqPresetDialogState extends State<_SaveEqPresetDialog> {
  final TextEditingController _nameCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a preset name');
      return;
    }
    widget.c.saveUserPreset(name);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: WinampWindow(
          title: 'SAVE PRESET',
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(context).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 30,
                  decoration: insetDecoration(color: Skin.insetFill),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: TextField(
                    controller: _nameCtrl,
                    autofocus: true,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _save(),
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Skin.textLight,
                      height: 1.1,
                    ),
                    cursorColor: Skin.textLight,
                    cursorWidth: 1.5,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'Preset name',
                      hintStyle: TextStyle(
                        fontFamily: 'BarlowSemiCondensed',
                        fontSize: 15,
                        color: Skin.hintColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: TextStyle(
                        fontFamily: 'BarlowSemiCondensed',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Skin.red,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Spacer(),
                    SkinButton(
                      width: 80,
                      height: 30,
                      onTap: () => Navigator.of(context).pop(),
                      child: Text('Cancel', style: SkinText.button(14)),
                    ),
                    const SizedBox(width: 8),
                    SkinButton(
                      width: 80,
                      height: 30,
                      onTap: _save,
                      child: Text('Save', style: SkinText.button(14)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Skinned dialog for deleting user equalizer presets.
Future<void> showDeleteEqPresetDialog(
  BuildContext context,
  PlayerController c,
) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => AnimatedBuilder(
      animation: c,
      builder: (ctx, _) => _DeleteEqPresetDialog(c: c),
    ),
  );
}

class _DeleteEqPresetDialog extends StatelessWidget {
  final PlayerController c;

  const _DeleteEqPresetDialog({required this.c});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: WinampWindow(
          title: 'DELETE PRESET',
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(context).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  constraints: const BoxConstraints(maxHeight: 240),
                  decoration: insetDecoration(color: Skin.insetFill),
                  clipBehavior: Clip.antiAlias,
                  child: c.userPresets.isEmpty
                      ? SizedBox(
                          height: 72,
                          child: Center(
                            child: Text(
                              'No saved presets',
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
                          itemExtent: 36,
                          itemCount: c.userPresets.length,
                          itemBuilder: (_, i) {
                            final preset = c.userPresets[i];
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      preset.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'BarlowSemiCondensed',
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: Skin.textLight,
                                      ),
                                    ),
                                  ),
                                  SkinButton(
                                    width: 70,
                                    height: 26,
                                    onTap: () =>
                                        c.deleteUserPreset(preset.name),
                                    child: Text(
                                      'Delete',
                                      style: SkinText.button(12),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 8),
                SkinButton(
                  width: 80,
                  height: 30,
                  onTap: () => Navigator.of(context).pop(),
                  child: Text('Close', style: SkinText.button(14)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Skinned EQ preset picker opened from the Equalizer window (`S`).
Future<void> showEqPresetsDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => AnimatedBuilder(
      animation: c,
      builder: (ctx, _) => _EqPresetsDialog(c: c),
    ),
  );
}

class _EqPresetsDialog extends StatelessWidget {
  final PlayerController c;

  const _EqPresetsDialog({required this.c});

  @override
  Widget build(BuildContext context) {
    final rows = <({String name, bool user})>[
      for (final p in kEqPresets) (name: p.name, user: false),
      for (final p in c.userPresets) (name: p.name, user: true),
    ];
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: WinampWindow(
          title: 'EQ PRESETS',
          showGrip: true,
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(context).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  constraints: const BoxConstraints(maxHeight: 320),
                  decoration: insetDecoration(color: Skin.insetFill),
                  clipBehavior: Clip.antiAlias,
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemExtent: 32,
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final row = rows[i];
                      final isCur = row.name == c.eqPresetName;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (row.user) {
                            c.applyUserPreset(row.name);
                          } else {
                            c.applyPreset(row.name);
                          }
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          color: isCur
                              ? Skin.selectionOverlay
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 20,
                                child: isCur
                                    ? Text(
                                        '•',
                                        style: TextStyle(
                                          color: Skin.gold,
                                          fontSize: 18,
                                          height: 1.0,
                                        ),
                                      )
                                    : null,
                              ),
                              Expanded(
                                child: Text(
                                  row.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'BarlowSemiCondensed',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: isCur
                                        ? Skin.selectionText
                                        : Skin.textLight,
                                  ),
                                ),
                              ),
                              if (row.user)
                                Text(
                                  'USER',
                                  style: TextStyle(
                                    fontFamily: 'BarlowSemiCondensed',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Skin.teal,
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
                SkinButton(
                  width: 80,
                  height: 30,
                  onTap: () => Navigator.of(context).pop(),
                  child: Text('Close', style: SkinText.button(14)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
                const SkinIcon(SkinIconType.logo, size: 56),
                const SizedBox(height: 8),
                Text(
                  'AMPLAYER',
                  style: SkinText.title(20)
                      .copyWith(color: Skin.textLight, shadows: const []),
                ),
                const SizedBox(height: 4),
                Text(
                  'A Winamp-inspired player, remastered in Flutter',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'BarlowSemiCondensed',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Skin.textLight,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: insetDecoration(color: Skin.insetFill),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Text(
                    'macOS  •  Windows  •  Linux  •  Android\nVersion 0.3.0',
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

const Set<String> _audioExtensions = {
  '.mp3',
  '.mp2',
  '.mp1',
  '.m4a',
  '.m4b',
  '.aac',
  '.flac',
  '.wav',
  '.ogg',
  '.oga',
  '.opus',
  '.aif',
  '.aiff',
  '.aifc',
  '.wma',
};

/// Opens a native folder picker and appends every audio file found inside
/// (recursively) to the playlist, skipping files already present.
Future<void> openFolderToPlaylist(
  BuildContext context,
  PlayerController c,
) async {
  try {
    final uri = await FilePicker.pickDirectory(dialogTitle: 'Add directory');
    if (uri == null || uri.scheme != 'file') return;
    final dir = uri.toFilePath();
    final files =
        Directory(dir)
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .map((f) => f.path)
            .where(
              (path) =>
                  _audioExtensions.contains(p.extension(path).toLowerCase()),
            )
            .toList()
          ..sort();
    if (files.isNotEmpty) c.addFiles(files);
  } catch (e) {
    debugPrint('Open folder error: $e');
  }
}

/// "Jump to track" dialog (`J`): type to filter and press Enter or click a
/// row to play that track.
Future<void> showJumpToTrackDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _JumpToTrackDialog(c: c),
  );
}

class _JumpToTrackDialog extends StatefulWidget {
  final PlayerController c;

  const _JumpToTrackDialog({required this.c});

  @override
  State<_JumpToTrackDialog> createState() => _JumpToTrackDialogState();
}

class _JumpToTrackDialogState extends State<_JumpToTrackDialog> {
  final TextEditingController _queryCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<int> get _matches {
    final q = _query.trim().toLowerCase();
    final c = widget.c;
    final out = <int>[];
    for (var i = 0; i < c.playlist.length; i++) {
      final t = c.playlist[i];
      if (q.isEmpty ||
          t.displayTitle.toLowerCase().contains(q) ||
          (t.album?.toLowerCase().contains(q) ?? false)) {
        out.add(i);
      }
    }
    return out;
  }

  void _playFirst() {
    final matches = _matches;
    if (matches.isEmpty) return;
    widget.c.playIndex(matches.first);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final matches = _matches;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 460),
        child: WinampWindow(
          title: 'JUMP TO TRACK',
          showGrip: true,
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(context).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 30,
                  decoration: insetDecoration(color: Skin.insetFill),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: TextField(
                    controller: _queryCtrl,
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    onSubmitted: (_) => _playFirst(),
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Skin.textLight,
                      height: 1.1,
                    ),
                    cursorColor: Skin.textLight,
                    cursorWidth: 1.5,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'type to jump, Enter plays first match',
                      hintStyle: TextStyle(
                        fontFamily: 'BarlowSemiCondensed',
                        fontSize: 15,
                        color: Skin.hintColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  constraints: const BoxConstraints(maxHeight: 260),
                  decoration: insetDecoration(color: Skin.insetFill),
                  clipBehavior: Clip.antiAlias,
                  child: matches.isEmpty
                      ? SizedBox(
                          height: 72,
                          child: Center(
                            child: Text(
                              c.playlist.isEmpty
                                  ? 'Playlist is empty'
                                  : 'No tracks match "${_query.trim()}"',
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
                          itemExtent: 28,
                          itemCount: matches.length,
                          itemBuilder: (_, row) {
                            final i = matches[row];
                            final t = c.playlist[i];
                            final isCur = i == c.currentIndex;
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                c.playIndex(i);
                                Navigator.of(context).pop();
                              },
                              child: Container(
                                color: isCur
                                    ? Skin.selectionOverlay
                                    : Colors.transparent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 34,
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
                                              ? Skin.selectionText
                                              : Skin.textLight,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      fmtDuration(t.duration),
                                      style: TextStyle(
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
                    Text(
                      '${matches.length} OF ${c.playlist.length} TRACKS',
                      style: SkinText.white(15),
                    ),
                    const Spacer(),
                    SkinButton(
                      width: 80,
                      height: 30,
                      onTap: () => Navigator.of(context).pop(),
                      child: Text('Close', style: SkinText.button(14)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Open URL" dialog (`Ctrl+L`): plays an HTTP(S) internet radio stream.
Future<void> showOpenUrlDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _OpenUrlDialog(c: c),
  );
}

class _OpenUrlDialog extends StatefulWidget {
  final PlayerController c;

  const _OpenUrlDialog({required this.c});

  @override
  State<_OpenUrlDialog> createState() => _OpenUrlDialogState();
}

class _OpenUrlDialogState extends State<_OpenUrlDialog> {
  final TextEditingController _urlCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final validation = validateStreamUrl(_urlCtrl.text);
    if (!validation.isValid) {
      setState(() => _error = validation.error ?? 'Invalid URL');
      return;
    }
    Navigator.of(context).pop();
    widget.c.openStreamUrl(validation.url!);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: WinampWindow(
          title: 'OPEN STREAM URL',
          showGrip: true,
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(context).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Play an internet radio stream (MP3 / OGG / Opus / FLAC)',
                  style: SkinText.white(15),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 30,
                  decoration: insetDecoration(color: Skin.insetFill),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: TextField(
                    controller: _urlCtrl,
                    autofocus: true,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.go,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _submit(),
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Skin.textLight,
                      height: 1.1,
                    ),
                    cursorColor: Skin.textLight,
                    cursorWidth: 1.5,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'https://example.com/stream.mp3',
                      hintStyle: TextStyle(
                        fontFamily: 'BarlowSemiCondensed',
                        fontSize: 15,
                        color: Skin.hintColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 18,
                  child: Text(
                    _error ?? '',
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Skin.red,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SkinButton(
                      width: 80,
                      height: 30,
                      onTap: () => Navigator.of(context).pop(),
                      child: Text('Cancel', style: SkinText.button(14)),
                    ),
                    const SizedBox(width: 6),
                    SkinButton(
                      width: 80,
                      height: 30,
                      onTap: _submit,
                      child: Text('Play', style: SkinText.button(14)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Jump to time" dialog (`Ctrl+J`): seeks the current track to a position
/// entered as `mm:ss` or plain seconds.
Future<void> showJumpToTimeDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _JumpToTimeDialog(c: c),
  );
}

class _JumpToTimeDialog extends StatefulWidget {
  final PlayerController c;

  const _JumpToTimeDialog({required this.c});

  @override
  State<_JumpToTimeDialog> createState() => _JumpToTimeDialogState();
}

class _JumpToTimeDialogState extends State<_JumpToTimeDialog> {
  final TextEditingController _timeCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _timeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final c = widget.c;
    if (!c.hasSource || c.duration <= Duration.zero) {
      setState(() => _error = 'No track loaded');
      return;
    }
    final parsed = parseTimeInput(_timeCtrl.text);
    if (parsed == null) {
      setState(() => _error = 'Enter seconds or mm:ss');
      return;
    }
    if (parsed > c.duration) {
      setState(
        () => _error = 'Beyond track length (${fmtDuration(c.duration)})',
      );
      return;
    }
    c.seek(parsed);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final track = c.currentTrack;
    final info = track == null
        ? 'No track loaded'
        : '${track.displayTitle}  •  '
              '${fmtDuration(c.position)} / ${fmtDuration(c.duration)}';
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: WinampWindow(
          title: 'JUMP TO TIME',
          showGrip: true,
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
              ),
            ),
          ],
          trailing: [
            titleButton(
              SkinIconType.close,
              () => Navigator.of(context).pop(),
              tooltip: 'Close',
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  info,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkinText.white(15),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 30,
                  decoration: insetDecoration(color: Skin.insetFill),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: TextField(
                    controller: _timeCtrl,
                    autofocus: true,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _submit(),
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Skin.textLight,
                      height: 1.1,
                    ),
                    cursorColor: Skin.textLight,
                    cursorWidth: 1.5,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'mm:ss or seconds, e.g. 1:30 or 90',
                      hintStyle: TextStyle(
                        fontFamily: 'BarlowSemiCondensed',
                        fontSize: 15,
                        color: Skin.hintColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 18,
                  child: Text(
                    _error ?? '',
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Skin.red,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SkinButton(
                      width: 80,
                      height: 30,
                      onTap: () => Navigator.of(context).pop(),
                      child: Text('Cancel', style: SkinText.button(14)),
                    ),
                    const SizedBox(width: 6),
                    SkinButton(
                      width: 80,
                      height: 30,
                      onTap: _submit,
                      child: Text('Jump', style: SkinText.button(14)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Skinned play history dialog (Ctrl+H).
Future<void> showHistoryDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _SavedTracksDialog(c: c, history: true),
  );
}

/// Skinned bookmarks dialog (main menu).
Future<void> showBookmarksDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _SavedTracksDialog(c: c, history: false),
  );
}

class _SavedTracksDialog extends StatefulWidget {
  final PlayerController c;
  final bool history;

  const _SavedTracksDialog({required this.c, required this.history});

  @override
  State<_SavedTracksDialog> createState() => _SavedTracksDialogState();
}

class _SavedTracksDialogState extends State<_SavedTracksDialog> {
  String? _notice;
  bool _noticeIsError = false;

  void _setNotice(String message, {required bool error}) {
    setState(() {
      _notice = message;
      _noticeIsError = error;
    });
  }

  Future<void> _play(SavedTrack entry) async {
    final missing = HistoryStore.isPathMissing(entry.path);
    final ok = await widget.c.playEntry(
      path: entry.path,
      title: entry.title,
      artist: entry.artist,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    _setNotice(
      missing
          ? 'File not found: ${entry.displayTitle}'
          : 'Cannot play: ${entry.displayTitle}',
      error: true,
    );
  }

  void _add(SavedTrack entry) {
    final added = widget.c.addEntryToPlaylist(
      path: entry.path,
      title: entry.title,
      artist: entry.artist,
    );
    _setNotice(
      added
          ? 'Added to playlist: ${entry.displayTitle}'
          : 'Already in playlist: ${entry.displayTitle}',
      error: false,
    );
  }

  void _remove(int index) {
    if (widget.history) {
      widget.c.removeHistoryAt(index);
    } else {
      widget.c.removeBookmarkAt(index);
    }
    setState(() => _notice = null);
  }

  void _clearAll() {
    widget.c.clearHistory();
    setState(() => _notice = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final isHistory = widget.history;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final rows = <SavedTrack>[
          if (isHistory) ...c.history else ...c.bookmarks,
        ];
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 540),
            child: WinampWindow(
              title: isHistory ? 'PLAY HISTORY' : 'BOOKMARKS',
              showGrip: true,
              leading: [
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: SkinButton(
                    width: 26,
                    height: 26,
                    child: const SkinIcon(SkinIconType.window, size: 14),
                  ),
                ),
              ],
              trailing: [
                titleButton(
                  SkinIconType.close,
                  () => Navigator.of(context).pop(),
                  tooltip: 'Close',
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      constraints: const BoxConstraints(maxHeight: 300),
                      decoration: insetDecoration(color: Skin.insetFill),
                      clipBehavior: Clip.antiAlias,
                      child: rows.isEmpty
                          ? SizedBox(
                              height: 80,
                              child: Center(
                                child: Text(
                                  isHistory
                                      ? 'No recently played tracks'
                                      : 'No bookmarks yet',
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
                              itemExtent: 34,
                              itemCount: rows.length,
                              itemBuilder: (_, i) {
                                final e = rows[i];
                                final missing = HistoryStore.isPathMissing(
                                  e.path,
                                );
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _play(e),
                                  child: Tooltip(
                                    message: missing
                                        ? 'File missing: ${e.path}'
                                        : 'Play ${e.displayTitle}',
                                    waitDuration: const Duration(
                                      milliseconds: 500,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.only(
                                        left: 8,
                                        right: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              e.displayTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily:
                                                    'BarlowSemiCondensed',
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                                color: missing
                                                    ? Skin.textDim
                                                    : Skin.textLight,
                                              ),
                                            ),
                                          ),
                                          if (missing)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                left: 6,
                                              ),
                                              child: Text(
                                                'MISSING',
                                                style: TextStyle(
                                                  fontFamily:
                                                      'BarlowSemiCondensed',
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: Skin.red,
                                                ),
                                              ),
                                            ),
                                          const SizedBox(width: 8),
                                          Text(
                                            fmtTimestamp(e.recordedAt),
                                            style: TextStyle(
                                              fontFamily: 'BarlowSemiCondensed',
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: Skin.textDim,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          SkinButton(
                                            width: 24,
                                            height: 24,
                                            tooltip: 'Add to playlist',
                                            onTap: () => _add(e),
                                            child: const SkinIcon(
                                              SkinIconType.plus,
                                              size: 10,
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          SkinButton(
                                            width: 24,
                                            height: 24,
                                            tooltip: isHistory
                                                ? 'Remove from history'
                                                : 'Remove bookmark',
                                            onTap: () => _remove(i),
                                            child: const SkinIcon(
                                              SkinIconType.close,
                                              size: 9,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    if (_notice != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(
                            _notice!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'BarlowSemiCondensed',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _noticeIsError ? Skin.red : Skin.teal,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (isHistory) ...[
                          SkinButton(
                            width: 90,
                            height: 30,
                            onTap: rows.isEmpty ? null : _clearAll,
                            child: Text(
                              'Clear All',
                              style: SkinText.button(14),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          isHistory
                              ? '${c.history.length} TRACKS'
                              : '${c.bookmarks.length} BOOKMARKS',
                          style: SkinText.white(15),
                        ),
                        const Spacer(),
                        SkinButton(
                          width: 80,
                          height: 30,
                          onTap: () => Navigator.of(context).pop(),
                          child: Text('Close', style: SkinText.button(14)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

const List<(String, String)> _shortcutHelp = [
  ('Space', 'Play / pause'),
  ('Z / B', 'Previous / next track'),
  ('X', 'Play'),
  ('C', 'Pause'),
  ('V', 'Stop'),
  ('Ctrl/Cmd+V', 'Stop after current track'),
  ('Shift+V', 'Stop with 3s fadeout (Cmd+Shift+V on macOS)'),
  ('S', 'Toggle shuffle'),
  ('R', 'Cycle repeat (off / all / one)'),
  ('M', 'Mute / unmute'),
  ('← / →', 'Seek back / forward 5 seconds'),
  ('↑ / ↓', 'Volume up / down 5%'),
  ('Numpad 5', 'Play / resume'),
  ('Numpad 4 / 6', 'Previous / next track'),
  ('Numpad 1 / 3', 'Jump 10 tracks back / forward'),
  ('Numpad 7 / 9', 'Rewind / fast-forward 5 seconds'),
  ('Numpad 8 / 2', 'Volume up / down 5%'),
  ('Numpad 0', 'Open files and play'),
  ('Numpad .', 'Jump to track'),
  ('Ctrl/Cmd+Numpad 0', 'Add directory'),
  ('L', 'Open files and play'),
  ('Shift+L', 'Open folder'),
  ('Ctrl/Cmd+L', 'Open stream URL'),
  ('J', 'Jump to track'),
  ('Ctrl/Cmd+J', 'Jump to time'),
  ('Ctrl/Cmd+T', 'Toggle elapsed / remaining time'),
  ('Alt+3', 'Show file info'),
  ('Playlist ↑ / ↓', 'Select previous / next track'),
  ('Playlist PgUp / PgDn', 'Select one page up / down'),
  ('Playlist Home / End', 'Select first / last track'),
  ('Playlist A-Z', 'Jump to next matching track'),
  ('Playlist Enter', 'Play selected track'),
  ('Ctrl/Cmd+A', 'Select all tracks'),
  ('Ctrl/Cmd+I', 'Invert selection'),
  ('Ctrl+Z / Ctrl+B', 'Select first / last track'),
  ('Alt+↑ / Alt+↓', 'Move selected tracks up / down'),
  ('Delete', 'Remove selected tracks'),
  ('Alt+Delete', 'Remove missing files'),
  ('Ctrl+Delete', 'Crop playlist to selected tracks'),
  ('Ctrl/Cmd+R', 'Reverse playlist order'),
  ('Ctrl/Cmd+Shift+R', 'Randomize playlist order'),
  ('Ctrl/Cmd+Shift+1', 'Sort by title'),
  ('Ctrl/Cmd+Shift+2', 'Sort by file name'),
  ('Ctrl/Cmd+Shift+3', 'Sort by file path'),
  ('Ctrl/Cmd+N', 'New playlist'),
  ('Ctrl/Cmd+O', 'Open playlist (M3U / PLS)'),
  ('Ctrl/Cmd+S', 'Save playlist as M3U'),
  ('Alt+E', 'Toggle Equalizer'),
  ('Alt+G', 'Toggle Playlist Editor'),
  ('Alt+L', 'Show all panels'),
  ('Alt+S', 'Cycle theme (built-ins + custom skins)'),
  ('EQ focused: 1–0', 'Raise EQ band 1–10 by 1 dB'),
  ('EQ focused: Q–P', 'Lower EQ band 1–10 by 1 dB'),
  ('EQ focused: `', 'Raise preamp by 1 dB'),
  ('EQ focused: Tab', 'Lower preamp by 1 dB'),
  ('EQ focused: N', 'Toggle EQ on / off'),
  ('EQ focused: A', 'Toggle EQ auto preamp'),
  ('EQ focused: S', 'Open EQ presets'),
  ('Ctrl/Cmd+=', 'Zoom in'),
  ('Ctrl/Cmd+-', 'Zoom out'),
  ('Ctrl/Cmd+0', 'Reset zoom (100%)'),
  ('Ctrl/Cmd+D', 'Double size (200%)'),
  ('Ctrl/Cmd+H', 'Show play history'),
  ('Ctrl/Cmd+Shift+H', 'Bookmark / unbookmark current track'),
  ('Ctrl+Alt+Space', 'Global: play / pause (desktop)'),
  ('Ctrl+Alt+← / →', 'Global: previous / next track (desktop)'),
  ('Ctrl+Alt+↑ / ↓', 'Global: volume up / down (desktop)'),
  ('Ctrl+Alt+V', 'Global: stop (desktop)'),
  ('F1', 'Show this help'),
];

/// Skinned keyboard shortcuts reference dialog (F1).
Future<void> showShortcutsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: WinampWindow(
          title: 'KEYBOARD SHORTCUTS',
          leading: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: SkinButton(
                width: 26,
                height: 26,
                child: const SkinIcon(SkinIconType.window, size: 14),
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
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 360,
                  decoration: insetDecoration(color: Skin.insetFill),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        for (final (key, action) in _shortcutHelp)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 156,
                                  child: Text(
                                    key,
                                    style: TextStyle(
                                      fontFamily: 'BarlowSemiCondensed',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: Skin.gold,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    action,
                                    style: TextStyle(
                                      fontFamily: 'BarlowSemiCondensed',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      color: Skin.textLight,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Global hotkeys work system-wide, even when amplayer is in '
                  'the background. Toggle them from the main menu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'BarlowSemiCondensed',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Skin.textDim,
                  ),
                ),
                const SizedBox(height: 8),
                SkinButton(
                  width: 80,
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

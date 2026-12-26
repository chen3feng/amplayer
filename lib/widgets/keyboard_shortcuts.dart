import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/player_controller.dart';
import 'actions.dart';

/// Global Winamp-style keyboard shortcuts for the player window.
///
/// Single-key bindings are suspended while a text field has focus so typing
/// into the playlist filter or dialogs works normally.
class AppShortcuts extends StatefulWidget {
  final PlayerController c;
  final Widget child;

  const AppShortcuts({super.key, required this.c, required this.child});

  @override
  State<AppShortcuts> createState() => _AppShortcutsState();
}

class _AppShortcutsState extends State<AppShortcuts> {
  final FocusNode _stageFocus = FocusNode(debugLabel: 'amplayer-stage');
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChange);
    _typing = _isTyping();
    // Make sure the stage owns focus as soon as the window appears so
    // single-key shortcuts work without clicking the window first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = FocusManager.instance.primaryFocus;
      if (p == null || p is FocusScopeNode) _stageFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChange);
    _stageFocus.dispose();
    super.dispose();
  }

  static bool _isTyping() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null ||
        ctx.findAncestorWidgetOfExactType<TextField>() != null;
  }

  void _onFocusChange() {
    final typing = _isTyping();
    if (typing != _typing && mounted) setState(() => _typing = typing);
    // When a text field loses focus (or nothing is focused any more), hand
    // focus back to the stage so the shortcuts keep working.
    final primary = FocusManager.instance.primaryFocus;
    if (!typing && (primary == null || primary is FocusScopeNode)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final p = FocusManager.instance.primaryFocus;
        if (p == null || p is FocusScopeNode) _stageFocus.requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final bindings = <ShortcutActivator, VoidCallback>{
      if (!_typing) ...{
        const SingleActivator(LogicalKeyboardKey.space): () => c.togglePlay(),
        const SingleActivator(LogicalKeyboardKey.keyZ): () => c.previous(),
        const SingleActivator(LogicalKeyboardKey.keyX): () => c.playOrResume(),
        const SingleActivator(LogicalKeyboardKey.keyC): () => c.pause(),
        const SingleActivator(LogicalKeyboardKey.keyV): () => c.stop(),
        const SingleActivator(LogicalKeyboardKey.keyV, control: true):
            c.toggleStopAfterCurrent,
        const SingleActivator(LogicalKeyboardKey.keyV, meta: true):
            c.toggleStopAfterCurrent,
        const SingleActivator(LogicalKeyboardKey.keyV, shift: true): () =>
            c.stopWithFade(),
        const SingleActivator(
          LogicalKeyboardKey.keyV,
          meta: true,
          shift: true,
        ): () =>
            c.stopWithFade(),
        const SingleActivator(LogicalKeyboardKey.keyB): () => c.next(),
        const SingleActivator(LogicalKeyboardKey.keyT, control: true):
            c.toggleTimeDisplay,
        const SingleActivator(LogicalKeyboardKey.keyT, meta: true):
            c.toggleTimeDisplay,
        const SingleActivator(LogicalKeyboardKey.keyS): c.toggleShuffle,
        const SingleActivator(LogicalKeyboardKey.keyR): c.cycleRepeat,
        const SingleActivator(LogicalKeyboardKey.keyM): c.toggleMute,
        const SingleActivator(LogicalKeyboardKey.keyL): () =>
            ejectPickFiles(context, c),
        const SingleActivator(LogicalKeyboardKey.keyL, shift: true): () =>
            openFolderToPlaylist(context, c),
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
            showOpenUrlDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.keyL, meta: true): () =>
            showOpenUrlDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.keyJ): () =>
            showJumpToTrackDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.keyJ, control: true): () =>
            showJumpToTimeDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.keyJ, meta: true): () =>
            showJumpToTimeDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.digit3, alt: true): () =>
            showFileInfoDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.equal, control: true):
            c.zoomIn,
        const SingleActivator(LogicalKeyboardKey.equal, meta: true): c.zoomIn,
        const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true):
            c.zoomIn,
        const SingleActivator(LogicalKeyboardKey.numpadAdd, meta: true):
            c.zoomIn,
        const SingleActivator(LogicalKeyboardKey.minus, control: true):
            c.zoomOut,
        const SingleActivator(LogicalKeyboardKey.minus, meta: true): c.zoomOut,
        const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true):
            c.zoomOut,
        const SingleActivator(LogicalKeyboardKey.numpadSubtract, meta: true):
            c.zoomOut,
        const SingleActivator(LogicalKeyboardKey.digit0, control: true):
            c.resetZoom,
        const SingleActivator(LogicalKeyboardKey.digit0, meta: true):
            c.resetZoom,
        const SingleActivator(LogicalKeyboardKey.keyD, control: true):
            c.toggleDoubleSize,
        const SingleActivator(LogicalKeyboardKey.keyD, meta: true):
            c.toggleDoubleSize,
        const SingleActivator(LogicalKeyboardKey.keyE, alt: true):
            c.toggleEqWindow,
        const SingleActivator(LogicalKeyboardKey.keyG, alt: true):
            c.togglePlaylistWindow,
        const SingleActivator(LogicalKeyboardKey.keyL, alt: true):
            c.showAllPanels,
        const SingleActivator(LogicalKeyboardKey.keyS, alt: true): c.cycleTheme,
        // Winamp numpad keys (laid out like a remote: 8/2 volume, 4/6 track,
        // 7/9 seek, 5 play, 1/3 jump 10 tracks, 0 open file).
        const SingleActivator(LogicalKeyboardKey.numpad0): () =>
            ejectPickFiles(context, c),
        const SingleActivator(LogicalKeyboardKey.numpad0, control: true): () =>
            openFolderToPlaylist(context, c),
        const SingleActivator(LogicalKeyboardKey.numpad0, meta: true): () =>
            openFolderToPlaylist(context, c),
        const SingleActivator(LogicalKeyboardKey.numpad1): () =>
            c.skipTracks(-10),
        const SingleActivator(LogicalKeyboardKey.numpad2): () =>
            c.setVolume(c.volume - 0.05),
        const SingleActivator(LogicalKeyboardKey.numpad3): () =>
            c.skipTracks(10),
        const SingleActivator(LogicalKeyboardKey.numpad4): () => c.previous(),
        const SingleActivator(LogicalKeyboardKey.numpad5): () =>
            c.playOrResume(),
        const SingleActivator(LogicalKeyboardKey.numpad6): () => c.next(),
        const SingleActivator(LogicalKeyboardKey.numpad7): () =>
            c.seek(c.position - const Duration(seconds: 5)),
        const SingleActivator(LogicalKeyboardKey.numpad8): () =>
            c.setVolume(c.volume + 0.05),
        const SingleActivator(LogicalKeyboardKey.numpad9): () =>
            c.seek(c.position + const Duration(seconds: 5)),
        const SingleActivator(LogicalKeyboardKey.numpadDecimal): () =>
            showJumpToTrackDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            c.seek(c.position - const Duration(seconds: 5)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            c.seek(c.position + const Duration(seconds: 5)),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            c.setVolume(c.volume + 0.05),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            c.setVolume(c.volume - 0.05),
        const SingleActivator(LogicalKeyboardKey.keyA, control: true):
            c.selectAllVisible,
        const SingleActivator(LogicalKeyboardKey.keyA, meta: true):
            c.selectAllVisible,
        const SingleActivator(LogicalKeyboardKey.keyI, control: true):
            c.invertSelection,
        const SingleActivator(LogicalKeyboardKey.keyI, meta: true):
            c.invertSelection,
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
            c.moveSelection(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
            c.moveSelection(1),
        const SingleActivator(LogicalKeyboardKey.delete): c.removeSelected,
        const SingleActivator(LogicalKeyboardKey.delete, alt: true): () =>
            removeMissingFilesAction(context, c),
        const SingleActivator(LogicalKeyboardKey.delete, control: true): () =>
            cropPlaylistAction(context, c),
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            c.selectFirst,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            c.selectLast,
        const SingleActivator(LogicalKeyboardKey.keyR, control: true):
            c.reversePlaylist,
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true):
            c.reversePlaylist,
        const SingleActivator(
          LogicalKeyboardKey.keyR,
          control: true,
          shift: true,
        ): c.shufflePlaylist,
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true, shift: true):
            c.shufflePlaylist,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
            newPlaylistAction(context, c),
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
            newPlaylistAction(context, c),
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): () =>
            openPlaylistFile(context, c),
        const SingleActivator(LogicalKeyboardKey.keyO, meta: true): () =>
            openPlaylistFile(context, c),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            exportPlaylistFile(c),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
            exportPlaylistFile(c),
        const SingleActivator(
          LogicalKeyboardKey.digit1,
          control: true,
          shift: true,
        ): () =>
            c.sortBy('title'),
        const SingleActivator(
          LogicalKeyboardKey.digit1,
          meta: true,
          shift: true,
        ): () =>
            c.sortBy('title'),
        const SingleActivator(
          LogicalKeyboardKey.digit2,
          control: true,
          shift: true,
        ): () =>
            c.sortBy('filename'),
        const SingleActivator(
          LogicalKeyboardKey.digit2,
          meta: true,
          shift: true,
        ): () =>
            c.sortBy('filename'),
        const SingleActivator(
          LogicalKeyboardKey.digit3,
          control: true,
          shift: true,
        ): () =>
            c.sortBy('path'),
        const SingleActivator(
          LogicalKeyboardKey.digit3,
          meta: true,
          shift: true,
        ): () =>
            c.sortBy('path'),
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): () =>
            showHistoryDialog(context, c),
        const SingleActivator(LogicalKeyboardKey.keyH, meta: true): () =>
            showHistoryDialog(context, c),
        const SingleActivator(
          LogicalKeyboardKey.keyH,
          control: true,
          shift: true,
        ): c.toggleCurrentTrackBookmark,
        const SingleActivator(LogicalKeyboardKey.keyH, meta: true, shift: true):
            c.toggleCurrentTrackBookmark,
        const SingleActivator(LogicalKeyboardKey.f1): () =>
            showShortcutsDialog(context),
      },
    };
    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(
        focusNode: _stageFocus,
        autofocus: true,
        child: widget.child,
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../skin.dart';
import '../state/player_controller.dart';
import '../utils/format.dart';
import 'actions.dart';
import 'skin_icons.dart';
import 'skin_widgets.dart';

const List<(LogicalKeyboardKey, String)> _letterKeys = [
  (LogicalKeyboardKey.keyA, 'a'),
  (LogicalKeyboardKey.keyB, 'b'),
  (LogicalKeyboardKey.keyC, 'c'),
  (LogicalKeyboardKey.keyD, 'd'),
  (LogicalKeyboardKey.keyE, 'e'),
  (LogicalKeyboardKey.keyF, 'f'),
  (LogicalKeyboardKey.keyG, 'g'),
  (LogicalKeyboardKey.keyH, 'h'),
  (LogicalKeyboardKey.keyI, 'i'),
  (LogicalKeyboardKey.keyJ, 'j'),
  (LogicalKeyboardKey.keyK, 'k'),
  (LogicalKeyboardKey.keyL, 'l'),
  (LogicalKeyboardKey.keyM, 'm'),
  (LogicalKeyboardKey.keyN, 'n'),
  (LogicalKeyboardKey.keyO, 'o'),
  (LogicalKeyboardKey.keyP, 'p'),
  (LogicalKeyboardKey.keyQ, 'q'),
  (LogicalKeyboardKey.keyR, 'r'),
  (LogicalKeyboardKey.keyS, 's'),
  (LogicalKeyboardKey.keyT, 't'),
  (LogicalKeyboardKey.keyU, 'u'),
  (LogicalKeyboardKey.keyV, 'v'),
  (LogicalKeyboardKey.keyW, 'w'),
  (LogicalKeyboardKey.keyX, 'x'),
  (LogicalKeyboardKey.keyY, 'y'),
  (LogicalKeyboardKey.keyZ, 'z'),
];

/// Playlist editor window: track list, filter field and playlist actions.
class PlaylistWindow extends StatefulWidget {
  final PlayerController c;

  /// When true the track list expands to fill the height given by the parent.
  /// Used on mobile portrait where the stage stretches to the full screen.
  final bool expand;

  /// When true the playlist is collapsed to its title bar.
  final bool shaded;

  const PlaylistWindow({
    super.key,
    required this.c,
    this.expand = false,
    this.shaded = false,
  });

  @override
  State<PlaylistWindow> createState() => _PlaylistWindowState();
}

class _PlaylistWindowState extends State<PlaylistWindow> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _filterCtrl = TextEditingController();
  final FocusNode _listFocus = FocusNode(debugLabel: 'playlist-list');
  int? _cursor;
  bool _listFocused = false;
  String _typeBuffer = '';
  Timer? _typeResetTimer;

  @override
  void dispose() {
    _typeResetTimer?.cancel();
    _scroll.dispose();
    _listFocus.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  int? _effectiveCursor(PlayerController c) {
    final cur = _cursor;
    if (cur != null &&
        cur >= 0 &&
        cur < c.playlist.length &&
        c.selected.contains(cur)) {
      return cur;
    }
    if (c.currentIndex >= 0 &&
        c.currentIndex < c.playlist.length &&
        (c.selected.isEmpty || c.selected.contains(c.currentIndex))) {
      return c.currentIndex;
    }
    for (final i in c.selected) {
      if (i >= 0 && i < c.playlist.length) return i;
    }
    if (c.currentIndex >= 0 && c.currentIndex < c.playlist.length) {
      return c.currentIndex;
    }
    return null;
  }

  int _pageSize() {
    if (!_scroll.hasClients) return 6;
    final viewport = _scroll.position.viewportDimension;
    if (viewport <= 0) return 6;
    return (viewport / 24).floor().clamp(1, 1000).toInt();
  }

  void _revealRow(PlayerController c, int trackIndex) {
    if (!_scroll.hasClients) return;
    final row = c.visibleIndices.indexOf(trackIndex);
    if (row < 0) return;
    final pos = _scroll.position;
    if (!pos.hasViewportDimension) return;
    const extent = 24.0;
    final top = row * extent;
    final bottom = top + extent;
    double? target;
    if (top < pos.pixels) {
      target = top;
    } else if (bottom > pos.pixels + pos.viewportDimension) {
      target = bottom - pos.viewportDimension;
    }
    if (target == null) return;
    _scroll.animateTo(
      target.clamp(0.0, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 80),
      curve: Curves.easeOut,
    );
  }

  void _selectRow(PlayerController c, int trackIndex) {
    setState(() => _cursor = trackIndex);
    c.selectOnly(trackIndex);
    _revealRow(c, trackIndex);
  }

  void _moveCursor(PlayerController c, int delta) {
    final visible = c.visibleIndices;
    if (visible.isEmpty) return;
    final cur = _effectiveCursor(c);
    var pos = cur == null ? -1 : visible.indexOf(cur);
    if (pos < 0) {
      pos = delta > 0 ? -1 : visible.length;
    }
    final next = (pos + delta).clamp(0, visible.length - 1);
    _selectRow(c, visible[next]);
  }

  void _moveCursorToEdge(PlayerController c, {required bool first}) {
    final visible = c.visibleIndices;
    if (visible.isEmpty) return;
    _selectRow(c, first ? visible.first : visible.last);
  }

  /// Type-ahead: jumps to the next visible entry whose display title starts
  /// with the typed prefix, cycling through matches. The buffer resets after
  /// one second of inactivity.
  void _typeJump(PlayerController c, String letter) {
    _typeResetTimer?.cancel();
    _typeResetTimer = Timer(const Duration(seconds: 1), () {
      _typeBuffer = '';
    });
    _typeBuffer = (_typeBuffer + letter).toLowerCase();
    // Repeating the same letter cycles through matches with that letter.
    final allSame = _typeBuffer.split('').every((ch) => ch == _typeBuffer[0]);
    final prefix = allSame ? _typeBuffer[0] : _typeBuffer;
    final visible = c.visibleIndices;
    if (visible.isEmpty) return;
    final cur = _effectiveCursor(c);
    final curPos = cur == null ? -1 : visible.indexOf(cur);
    for (var step = 1; step <= visible.length; step++) {
      final pos = (curPos + step) % visible.length;
      final idx = visible[pos];
      if (c.playlist[idx].displayTitle.toLowerCase().startsWith(prefix)) {
        _selectRow(c, idx);
        return;
      }
    }
  }

  void _playSelected(PlayerController c) {
    final cur = _effectiveCursor(c);
    int? target;
    if (cur != null && c.selected.contains(cur)) {
      target = cur;
    } else if (c.selected.isNotEmpty) {
      final visible = c.visibleIndices;
      final visibleSel = visible.where(c.selected.contains);
      target = visibleSel.isNotEmpty ? visibleSel.first : c.selected.first;
    }
    if (target == null || target < 0 || target >= c.playlist.length) return;
    setState(() => _cursor = target);
    c.playIndex(target);
    _revealRow(c, target);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final visible = c.visibleIndices;

    final isDesktop = defaultTargetPlatform != TargetPlatform.android;
    return WinampWindow(
      title: 'PLAYLIST EDITOR',
      showGrip: true,
      expand: widget.expand,
      shaded: widget.shaded,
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
        if (isDesktop) shadeButton(widget.shaded, c.togglePlaylistShade),
        titleButton(
          SkinIconType.minimize,
          c.togglePlaylistWindow,
          tooltip: 'Hide playlist',
        ),
        titleButton(
          SkinIconType.close,
          c.togglePlaylistWindow,
          tooltip: 'Hide playlist',
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        child: Column(
          mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (widget.expand)
              Expanded(child: _listBox(c, visible))
            else
              SizedBox(height: 144, child: _listBox(c, visible)),
            const SizedBox(height: 6),
            _selectBar(c),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _bottomBar(context, c),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listBox(PlayerController c, List<int> visible) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _moveCursor(c, -1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _moveCursor(c, 1),
        const SingleActivator(LogicalKeyboardKey.pageUp): () =>
            _moveCursor(c, -_pageSize()),
        const SingleActivator(LogicalKeyboardKey.pageDown): () =>
            _moveCursor(c, _pageSize()),
        const SingleActivator(LogicalKeyboardKey.home): () =>
            _moveCursorToEdge(c, first: true),
        const SingleActivator(LogicalKeyboardKey.end): () =>
            _moveCursorToEdge(c, first: false),
        const SingleActivator(LogicalKeyboardKey.enter): () => _playSelected(c),
        const SingleActivator(LogicalKeyboardKey.numpadEnter): () =>
            _playSelected(c),
        for (final (key, letter) in _letterKeys) ...{
          SingleActivator(key): () => _typeJump(c, letter),
          SingleActivator(key, shift: true): () => _typeJump(c, letter),
        },
      },
      child: Focus(
        focusNode: _listFocus,
        onFocusChange: (focused) {
          if (focused != _listFocused && mounted) {
            setState(() => _listFocused = focused);
          }
        },
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _listFocus.requestFocus(),
          child: Container(
            // Always keep a foreground decoration so toggling the focus ring
            // does not change the widget tree shape: that would rebuild the
            // list from scratch and reset its scroll offset to the top.
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Skin.insetRadius),
              border: Border.all(
                color: _listFocused
                    ? Skin.blueHi.withValues(alpha: 0.75)
                    : Colors.transparent,
                width: 1,
              ),
            ),
            decoration: insetDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Skin.playlistBg[0], Skin.playlistBg[1]],
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: visible.isEmpty ? _emptyState(c) : _trackList(c, visible),
          ),
        ),
      ),
    );
  }

  Widget _emptyState(PlayerController c) {
    final text = c.filter.trim().isNotEmpty
        ? 'No tracks match "${c.filter}"'
        : 'Playlist is empty — click Add to load music';
    return Center(
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'BarlowSemiCondensed',
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: Skin.hintColor,
        ),
      ),
    );
  }

  Widget _trackList(PlayerController c, List<int> visible) {
    final canReorder = c.filter.trim().isEmpty;
    final Widget list;
    if (canReorder) {
      list = ReorderableListView.builder(
        scrollController: _scroll,
        padding: const EdgeInsets.only(right: 11),
        itemExtent: 24,
        buildDefaultDragHandles: false,
        onReorderItem: c.reorder,
        proxyDecorator: (child, index, animation) =>
            Material(color: Colors.transparent, elevation: 0, child: child),
        itemCount: visible.length,
        itemBuilder: (context, row) => _trackRow(c, row, visible[row]),
      );
    } else {
      list = ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.only(right: 11),
        itemExtent: 24,
        itemCount: visible.length,
        itemBuilder: (context, row) => _trackRow(c, row, visible[row]),
      );
    }

    return ScrollbarTheme(
      data: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(Skin.scrollThumb),
        trackColor: WidgetStateProperty.all(Skin.scrollTrack),
        trackBorderColor: WidgetStateProperty.all(Skin.scrollBorder),
        thickness: WidgetStateProperty.all(7),
        radius: const Radius.circular(1),
        crossAxisMargin: 3,
        mainAxisMargin: 3,
      ),
      child: Scrollbar(controller: _scroll, thumbVisibility: true, child: list),
    );
  }

  Widget _trackRow(PlayerController c, int row, int i) {
    final t = c.playlist[i];
    final isCurrent = i == c.currentIndex;
    final isSelected = c.selected.contains(i) && !isCurrent;
    final canReorder = c.filter.trim().isEmpty;

    return KeyedSubtree(
      key: ValueKey('track_${t.id}'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _listFocus.requestFocus();
          final kb = HardwareKeyboard.instance;
          if (kb.isControlPressed || kb.isMetaPressed || kb.isShiftPressed) {
            c.toggleSelect(i);
            setState(() => _cursor = i);
          } else {
            setState(() => _cursor = i);
            c.playIndex(i);
          }
        },
        onLongPress: () => c.toggleSelect(i),
        child: Container(
          decoration: isCurrent
              ? BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Skin.playlistCurrent[0], Skin.playlistCurrent[1]],
                  ),
                  border: Border(
                    top: BorderSide(
                      color: Skin.playlistCurrentBorder[0],
                      width: 1,
                    ),
                    bottom: BorderSide(
                      color: Skin.playlistCurrentBorder[1],
                      width: 1,
                    ),
                  ),
                )
              : isSelected
              ? BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Skin.playlistSelected[0],
                      Skin.playlistSelected[1],
                    ],
                  ),
                  border: Border(
                    top: BorderSide(
                      color: Skin.playlistSelectedBorder[0],
                      width: 1,
                    ),
                    bottom: BorderSide(
                      color: Skin.playlistSelectedBorder[1],
                      width: 1,
                    ),
                  ),
                )
              : null,
          padding: const EdgeInsets.only(left: 2, right: 8),
          child: Row(
            children: [
              if (canReorder)
                ReorderableDragStartListener(
                  index: row,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox(
                      width: 18,
                      height: 24,
                      child: Center(
                        child: SkinIcon(
                          SkinIconType.grip,
                          size: 11,
                          color: isCurrent
                              ? Skin.playlistCurrentText
                              : Skin.playlistTextDim,
                        ),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${i + 1}. ${t.displayTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'BarlowSemiCondensed',
                    fontSize: 17,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                    color: isCurrent
                        ? Skin.playlistCurrentText
                        : Skin.playlistText,
                    height: 1.0,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                t.isStream ? 'STREAM' : fmtDuration(t.duration),
                style: TextStyle(
                  fontFamily: 'BarlowSemiCondensed',
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: isCurrent
                      ? Skin.playlistCurrentText
                      : Skin.playlistText,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selectBar(PlayerController c) {
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          SkinButton(
            width: 26,
            height: 26,
            tooltip: 'Clear selection / filter',
            onTap: () {
              _filterCtrl.clear();
              c.clearFilterAndSelection();
            },
            child: const SkinIcon(SkinIconType.close, size: 12),
          ),
          const SizedBox(width: 6),
          Text(
            'Select:',
            style: SkinText.base.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Skin.textLight,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 28,
              decoration: insetDecoration(color: Skin.insetFill),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: TextField(
                controller: _filterCtrl,
                onChanged: c.setFilter,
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
                  hintText: 'type to filter',
                  hintStyle: TextStyle(
                    fontFamily: 'BarlowSemiCondensed',
                    fontSize: 15,
                    color: Skin.hintColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 3),
          skinMenu(
            tooltip: 'Jump to track',
            child: SkinButton(
              width: 32,
              height: 28,
              child: const SkinIcon(SkinIconType.arrowDown, size: 14),
            ),
            itemBuilder: (context) => [
              if (c.playlist.isEmpty)
                skinMenuItem('none', 'No tracks', enabled: false),
              for (var i = 0; i < c.playlist.length; i++)
                skinMenuItem(
                  '$i',
                  '${i + 1}. ${c.playlist[i].displayTitle}',
                  checked: i == c.currentIndex,
                ),
            ],
            onSelected: (v) {
              final i = int.tryParse(v);
              if (i != null) c.playIndex(i);
            },
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(BuildContext context, PlayerController c) {
    final hasFilter = c.filter.trim().isNotEmpty;
    final count = c.visibleIndices.length;
    final info = hasFilter
        ? 'FILTER: $count OF ${c.playlist.length}'
        : '${c.playlistName}: ${c.playlist.length} ITEMS';

    return SizedBox(
      height: 28,
      child: Row(
        children: [
          skinMenu(
            tooltip: 'Add files or directory',
            child: SkinButton(
              width: 46,
              height: 28,
              child: Text('Add', style: SkinText.button(14)),
            ),
            itemBuilder: (context) => [
              skinMenuItem('files', 'Add files...'),
              skinMenuItem('dir', 'Add dir...'),
            ],
            onSelected: (v) async {
              if (v == 'files') {
                await addFilesToPlaylist(context, c);
              } else if (v == 'dir') {
                await openFolderToPlaylist(context, c);
              }
            },
          ),
          const SizedBox(width: 4),
          SkinButton(
            width: 44,
            height: 28,
            tooltip: 'Remove selected',
            onTap: c.removeSelected,
            child: Text('Del', style: SkinText.button(14)),
          ),
          const SizedBox(width: 4),
          SkinButton(
            width: 44,
            height: 28,
            tooltip: 'Select all / none',
            onTap: c.toggleSelectAll,
            child: Text('Sel', style: SkinText.button(14)),
          ),
          const SizedBox(width: 4),
          skinMenu(
            tooltip: 'Sort playlist',
            child: SkinButton(
              width: 52,
              height: 28,
              child: Text('Sort', style: SkinText.button(14)),
            ),
            itemBuilder: (context) => [
              skinMenuItem('title', 'By title'),
              skinMenuItem('artist', 'By artist'),
              skinMenuItem('filename', 'By file name'),
              skinMenuItem('path', 'By file path'),
              skinMenuItem('duration', 'By duration'),
              const PopupMenuDivider(height: 8),
              skinMenuItem('shuffle', 'Shuffle order'),
              skinMenuItem('reverse', 'Reverse order'),
            ],
            onSelected: (v) {
              if (v == 'shuffle') {
                c.shufflePlaylist();
              } else if (v == 'reverse') {
                c.reversePlaylist();
              } else {
                c.sortBy(v);
              }
            },
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 28,
              decoration: insetDecoration(color: Skin.insetFill),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  info,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'BarlowSemiCondensed',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Skin.textLight,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          skinMenu(
            tooltip: 'Playlist options',
            child: SkinButton(
              width: 84,
              height: 28,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Playlist', style: SkinText.button(14)),
                  const SizedBox(width: 4),
                  const SkinIcon(SkinIconType.arrowDown, size: 11),
                ],
              ),
            ),
            itemBuilder: (context) => [
              skinMenuItem('new', 'New playlist'),
              skinMenuItem('open', 'Open playlist...'),
              skinMenuItem('save', 'Save playlist as M3U...'),
              const PopupMenuDivider(height: 8),
              skinMenuItem('add', 'Add files...'),
              skinMenuItem('addDir', 'Add dir...'),
              skinMenuItem('openUrl', 'Open URL...'),
              skinMenuItem('import', 'Import M3U / PLS...'),
              skinMenuItem('exportM3u', 'Export M3U...'),
              skinMenuItem('exportPls', 'Export PLS...'),
              const PopupMenuDivider(height: 8),
              skinMenuItem('crop', 'Crop to selection'),
              skinMenuItem('reverse', 'Reverse order'),
              skinMenuItem('shuffle', 'Shuffle order'),
              skinMenuItem('removeMissing', 'Remove missing files...'),
              const PopupMenuDivider(height: 8),
              skinMenuItem('library', 'Media Library'),
              const PopupMenuDivider(height: 8),
              skinMenuItem('clear', 'Clear playlist'),
            ],
            onSelected: (v) async {
              switch (v) {
                case 'new':
                  await newPlaylistAction(context, c);
                  _filterCtrl.clear();
                  break;
                case 'open':
                  await openPlaylistFile(context, c);
                  _filterCtrl.clear();
                  break;
                case 'save':
                  await exportPlaylistFile(c);
                  break;
                case 'add':
                  await addFilesToPlaylist(context, c);
                  break;
                case 'addDir':
                  await openFolderToPlaylist(context, c);
                  break;
                case 'openUrl':
                  await showOpenUrlDialog(context, c);
                  break;
                case 'import':
                  await importPlaylistFile(c);
                  break;
                case 'exportM3u':
                  await exportPlaylistFile(c);
                  break;
                case 'exportPls':
                  await exportPlaylistFile(c, pls: true);
                  break;
                case 'crop':
                  await cropPlaylistAction(context, c);
                  break;
                case 'reverse':
                  c.reversePlaylist();
                  break;
                case 'shuffle':
                  c.shufflePlaylist();
                  break;
                case 'removeMissing':
                  await removeMissingFilesAction(context, c);
                  break;
                case 'library':
                  await showMediaLibrary(context, c);
                  break;
                case 'clear':
                  _filterCtrl.clear();
                  c.clearPlaylist();
                  break;
              }
            },
          ),
        ],
      ),
    );
  }
}

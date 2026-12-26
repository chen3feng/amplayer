import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../services/desktop_shell.dart';
import '../skin.dart';
import '../state/player_controller.dart';
import '../state/visualizer_settings.dart';
import '../utils/format.dart';
import '../utils/replaygain.dart';
import 'actions.dart';
import 'digital_display.dart';
import 'marquee_text.dart';
import 'output_device_dialog.dart';
import 'skin_icons.dart';
import 'skin_widgets.dart';
import 'visualizer.dart';

/// Compact main-menu entry so the long W menu still fits on short screens.
PopupMenuItem<String> _mainMenuItem(
  String value,
  String label, {
  bool checked = false,
  bool enabled = true,
}) =>
    skinMenuItem(value, label, checked: checked, enabled: enabled, height: 30);

/// Main player window: display, spectrum, seek bar and transport controls.
class MainWindow extends StatelessWidget {
  final PlayerController c;

  /// When true the main player is collapsed to its title bar.
  final bool shaded;

  const MainWindow({super.key, required this.c, this.shaded = false});

  @override
  Widget build(BuildContext context) {
    final isDesktop = defaultTargetPlatform != TargetPlatform.android;
    return Listener(
      onPointerDown: (event) {
        if ((event.buttons & kSecondaryMouseButton) != 0) {
          _showMainMenuAt(context, event.position);
        }
      },
      child: WinampWindow(
        title: 'AMPLAYER',
        shaded: shaded,
        leading: [
          _mainMenuButton(
            context,
            child: SkinButton(
              width: 26,
              height: 26,
              tooltip: 'Main menu',
              child: Text(
                'W',
                style: SkinText.button(17).copyWith(height: 1.0),
              ),
            ),
          ),
          _mainMenuButton(
            context,
            child: SkinButton(
              width: 26,
              height: 26,
              tooltip: 'Main menu',
              child: const SkinIcon(SkinIconType.arrowDown, size: 13),
            ),
          ),
        ],
        trailing: [
          if (isDesktop) shadeButton(shaded, c.toggleMainShade),
          titleButton(SkinIconType.minimize, () {
            if (c.showEq) c.toggleEqWindow();
            if (c.showPlaylist) c.togglePlaylistWindow();
          }, tooltip: 'Collapse panels'),
          titleButton(SkinIconType.close, exitApp, tooltip: 'Exit'),
        ],
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 160,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _DisplayScreen(c: c)),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 182,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _VolumeControl(c: c),
                          const SizedBox(height: 4),
                          _BalanceControl(c: c),
                          const Spacer(),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _panelButton(
                                'EQ',
                                c.showEq,
                                c.toggleEqWindow,
                                tooltip: 'Equalizer',
                              ),
                              const SizedBox(width: 4),
                              _panelButton(
                                'ML',
                                false,
                                () => showMediaLibrary(context, c),
                                tooltip: 'Media Library',
                              ),
                              const SizedBox(width: 4),
                              _panelButton(
                                'PL',
                                c.showPlaylist,
                                c.togglePlaylistWindow,
                                tooltip: 'Playlist Editor',
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              SeekBar(
                value: c.duration.inMilliseconds > 0
                    ? c.position.inMilliseconds / c.duration.inMilliseconds
                    : 0.0,
                onChangeEnd: c.seekFraction,
                onSeekRelative: (delta) => c.seek(c.position + delta),
                enabled: c.duration.inMilliseconds > 0,
              ),
              const SizedBox(height: 6),
              _ControlsRow(c: c),
            ],
          ),
        ),
      ),
    );
  }

  List<PopupMenuEntry<String>> _mainMenuItems(BuildContext context) => [
    _mainMenuItem('add', 'Add files...'),
    _mainMenuItem('add_dir', 'Add dir...'),
    _mainMenuItem('open_url', 'Open URL...'),
    _mainMenuItem('library', 'Media Library'),
    _mainMenuItem('file_info', 'File info...'),
    const PopupMenuDivider(height: 4),
    _mainMenuItem('new_playlist', 'New playlist'),
    _mainMenuItem('open_playlist', 'Open playlist...'),
    _mainMenuItem('save_playlist', 'Save playlist as M3U...'),
    _mainMenuItem('remove_missing', 'Remove missing files...'),
    const PopupMenuDivider(height: 4),
    _mainMenuItem('eq', 'Equalizer', checked: c.showEq),
    _mainMenuItem('pl', 'Playlist Editor', checked: c.showPlaylist),
    _mainMenuItem('output_device', 'Output Device...'),
    if (defaultTargetPlatform != TargetPlatform.android) ...[
      const PopupMenuDivider(height: 4),
      _mainMenuItem('always_on_top', 'Always on top', checked: c.alwaysOnTop),
      _mainMenuItem('windowshade', 'Windowshade', checked: c.shadeMain),
      _mainMenuItem('zoom_in', 'Zoom in'),
      _mainMenuItem('zoom_out', 'Zoom out'),
      _mainMenuItem('zoom_reset', 'Reset zoom'),
      _mainMenuItem('double_size', 'Double size', checked: c.zoom == 2.0),
    ],
    _mainMenuItem('mute', c.muted ? 'Unmute' : 'Mute', checked: c.muted),
    _mainMenuItem('time_remaining', 'Time remaining', checked: c.timeRemaining),
    _mainMenuItem(
      'stop_after',
      'Stop after current',
      checked: c.stopAfterCurrent,
    ),
    _mainMenuItem('stop_fade', 'Stop with fadeout'),
    _mainMenuItem('gapless', 'Gapless playback', checked: c.gapless),
    _mainMenuItem('crossfade', 'Crossfade', checked: c.crossfade),
    _mainMenuItem(
      'crossfade_duration',
      'Crossfade duration: ${c.crossfadeSeconds}s',
    ),
    const PopupMenuDivider(height: 4),
    _mainMenuItem(
      'rg_off',
      'ReplayGain: Off',
      checked: c.replayGainMode == ReplayGainMode.off,
    ),
    _mainMenuItem(
      'rg_track',
      'ReplayGain: Track',
      checked: c.replayGainMode == ReplayGainMode.track,
    ),
    _mainMenuItem(
      'rg_album',
      'ReplayGain: Album',
      checked: c.replayGainMode == ReplayGainMode.album,
    ),
    const PopupMenuDivider(height: 4),
    _mainMenuItem('jump_time', 'Jump to time...'),
    const PopupMenuDivider(height: 4),
    for (final t in c.availableThemes)
      _mainMenuItem(
        'theme:${t.key}',
        'Theme: ${t.label}',
        checked: c.activeSkinKey == t.key,
      ),
    _mainMenuItem('skin_open', 'Open skin (.wsz)...'),
    const PopupMenuDivider(height: 4),
    _mainMenuItem('history', 'History...'),
    _mainMenuItem('bookmarks', 'Bookmarks...'),
    _mainMenuItem(
      'bookmark_current',
      'Bookmark current track',
      checked: c.isCurrentTrackBookmarked,
      enabled: c.currentTrack != null,
    ),
    if (supportsDesktopShell)
      _mainMenuItem(
        'global_hotkeys',
        'Global hotkeys',
        checked: c.globalHotkeysEnabled,
      ),
    _mainMenuItem('shortcuts', 'Keyboard shortcuts...'),
    _mainMenuItem('about', 'About amplayer'),
    const PopupMenuDivider(height: 8),
    _mainMenuItem(
      'viz_bars',
      'Visualizer: Bars',
      checked: c.visualizerMode == VisualizerMode.bars,
    ),
    _mainMenuItem(
      'viz_scope',
      'Visualizer: Oscilloscope',
      checked: c.visualizerMode == VisualizerMode.oscilloscope,
    ),
    _mainMenuItem(
      'viz_classic',
      'Visualizer style: Classic',
      checked: c.visualizerStyle == VisualizerStyle.classic,
    ),
    _mainMenuItem(
      'viz_dots',
      'Visualizer style: Dots',
      checked: c.visualizerStyle == VisualizerStyle.dots,
    ),
    _mainMenuItem(
      'track_notifier',
      'Track change notifier',
      checked: c.trackNotifierEnabled,
    ),
    const PopupMenuDivider(height: 8),
    _mainMenuItem('exit', 'Exit'),
  ];

  Future<void> _onMainMenuSelected(BuildContext context, String v) async {
    if (v.startsWith('theme:')) {
      final key = v.substring('theme:'.length);
      for (final t in c.availableThemes) {
        if (t.key == key) {
          c.setSkinTheme(t);
          break;
        }
      }
      return;
    }
    switch (v) {
      case 'add':
        await ejectPickFiles(context, c);
        break;
      case 'add_dir':
        await openFolderToPlaylist(context, c);
        break;
      case 'open_url':
        await showOpenUrlDialog(context, c);
        break;
      case 'library':
        await showMediaLibrary(context, c);
        break;
      case 'history':
        await showHistoryDialog(context, c);
        break;
      case 'bookmarks':
        await showBookmarksDialog(context, c);
        break;
      case 'bookmark_current':
        c.toggleCurrentTrackBookmark();
        break;
      case 'file_info':
        await showFileInfoDialog(context, c);
        break;
      case 'new_playlist':
        await newPlaylistAction(context, c);
        break;
      case 'open_playlist':
        await openPlaylistFile(context, c);
        break;
      case 'save_playlist':
        await exportPlaylistFile(c);
        break;
      case 'remove_missing':
        await removeMissingFilesAction(context, c);
        break;
      case 'eq':
        c.toggleEqWindow();
        break;
      case 'pl':
        c.togglePlaylistWindow();
        break;
      case 'output_device':
        await showOutputDeviceDialog(context, c);
        break;
      case 'always_on_top':
        c.toggleAlwaysOnTop();
        break;
      case 'windowshade':
        c.toggleMainShade();
        break;
      case 'zoom_in':
        c.zoomIn();
        break;
      case 'zoom_out':
        c.zoomOut();
        break;
      case 'zoom_reset':
        c.resetZoom();
        break;
      case 'double_size':
        c.toggleDoubleSize();
        break;
      case 'mute':
        c.toggleMute();
        break;
      case 'time_remaining':
        c.toggleTimeDisplay();
        break;
      case 'stop_after':
        c.toggleStopAfterCurrent();
        break;
      case 'stop_fade':
        await c.stopWithFade();
        break;
      case 'gapless':
        c.toggleGapless();
        break;
      case 'crossfade':
        c.toggleCrossfade();
        break;
      case 'crossfade_duration':
        await _showCrossfadeDurationDialog(context);
        break;
      case 'rg_off':
        c.setReplayGainMode(ReplayGainMode.off);
        break;
      case 'rg_track':
        c.setReplayGainMode(ReplayGainMode.track);
        break;
      case 'rg_album':
        c.setReplayGainMode(ReplayGainMode.album);
        break;
      case 'jump_time':
        await showJumpToTimeDialog(context, c);
        break;
      case 'skin_open':
        await openWszSkin(context, c);
        break;
      case 'viz_bars':
        c.setVisualizerMode(VisualizerMode.bars);
        break;
      case 'viz_scope':
        c.setVisualizerMode(VisualizerMode.oscilloscope);
        break;
      case 'viz_classic':
        c.setVisualizerStyle(VisualizerStyle.classic);
        break;
      case 'viz_dots':
        c.setVisualizerStyle(VisualizerStyle.dots);
        break;
      case 'track_notifier':
        c.toggleTrackNotifier();
        break;
      case 'global_hotkeys':
        c.toggleGlobalHotkeys();
        break;
      case 'shortcuts':
        await showShortcutsDialog(context);
        break;
      case 'about':
        await showAbout(context);
        break;
      case 'exit':
        exitApp();
        break;
    }
  }

  /// Lets the user pick the crossfade length from the main menu.
  Future<void> _showCrossfadeDurationDialog(BuildContext context) async {
    final picked = await showDialog<int>(
      context: context,
      barrierColor: const Color(0xAA000000),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: WinampWindow(
            title: 'CROSSFADE DURATION',
            showGrip: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in const [2, 3, 4, 5])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: SkinButton(
                        height: 34,
                        active: c.crossfadeSeconds == s,
                        onTap: () => Navigator.of(ctx).pop(s),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GreenLed(on: c.crossfadeSeconds == s, size: 9),
                            const SizedBox(width: 6),
                            Text(
                              'Crossfade duration: ${s}s',
                              style: SkinText.button(14),
                            ),
                          ],
                        ),
                      ),
                    ),
                  SkinButton(
                    height: 30,
                    onTap: () => Navigator.of(ctx).pop(),
                    child: Text('Cancel', style: SkinText.button(13)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (picked != null) c.setCrossfadeSeconds(picked);
  }

  /// Opens the main menu at [globalPosition] (right-click anywhere in the
  /// main window), styled the same as the menu button popup.
  Future<void> _showMainMenuAt(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) return;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(globalPosition, globalPosition),
      Offset.zero & overlay.size,
    );
    final selected = await showMenu<String>(
      context: context,
      position: position,
      items: _mainMenuItems(context),
      color: Skin.menuBg,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: Skin.menuShape,
    );
    if (selected == null || !context.mounted) return;
    await _onMainMenuSelected(context, selected);
  }

  PopupMenuButton<String> _mainMenuButton(
    BuildContext context, {
    required Widget child,
  }) {
    return skinMenu(
      tooltip: 'Main menu',
      child: child,
      itemBuilder: _mainMenuItems,
      onSelected: (v) => _onMainMenuSelected(context, v),
    );
  }

  Widget _panelButton(
    String label,
    bool active,
    VoidCallback onTap, {
    String? tooltip,
  }) {
    return SkinButton(
      width: 58,
      height: 28,
      onTap: onTap,
      tooltip: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GreenLed(on: active, size: 9),
          const SizedBox(width: 4),
          Text(label, style: SkinText.button(14)),
        ],
      ),
    );
  }
}

/// Mute toggle + compact volume slider in the top-right of the display row.
class _VolumeControl extends StatelessWidget {
  final PlayerController c;

  const _VolumeControl({required this.c});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: Row(
        children: [
          SkinButton(
            width: 28,
            height: 22,
            active: c.muted,
            onTap: c.toggleMute,
            tooltip: c.muted ? 'Unmute' : 'Mute',
            child: SkinIcon(
              c.muted ? SkinIconType.mute : SkinIconType.volume,
              size: 14,
              color: c.muted ? Skin.green : Skin.onButton,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: 'Volume ${(c.volume * 100).round()}%',
              waitDuration: const Duration(milliseconds: 450),
              child: VolumeSlider(
                value: c.volume,
                muted: c.muted,
                onChanged: c.setVolume,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Left/right balance slider below the volume control.
class _BalanceControl extends StatelessWidget {
  final PlayerController c;

  const _BalanceControl({required this.c});

  @override
  Widget build(BuildContext context) {
    final pct = (c.balance * 100).round();
    final label = pct == 0
        ? 'Balance center'
        : pct < 0
        ? 'Balance left ${-pct}%'
        : 'Balance right $pct%';
    final labelStyle = SkinText.label(11)
        .copyWith(color: Skin.textDim, letterSpacing: 0);
    return SizedBox(
      height: 22,
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: Text('L', textAlign: TextAlign.center, style: labelStyle),
          ),
          Expanded(
            child: Tooltip(
              message: '$label (double-click to center)',
              waitDuration: const Duration(milliseconds: 450),
              child: BalanceSlider(value: c.balance, onChanged: c.setBalance),
            ),
          ),
          SizedBox(
            width: 14,
            child: Text('R', textAlign: TextAlign.center, style: labelStyle),
          ),
        ],
      ),
    );
  }
}

class _DisplayScreen extends StatelessWidget {
  final PlayerController c;

  const _DisplayScreen({required this.c});

  @override
  Widget build(BuildContext context) {
    final track = c.currentTrack;
    final trackDuration = track?.duration;
    final title = track == null
        ? 'NO TRACK LOADED'
        : '${c.currentIndex + 1}. ${c.nowPlayingTitle ?? track.displayTitle}'
              '${trackDuration != null ? ' (${fmtDuration(trackDuration)})' : ''}';
    final timeText = c.timeDisplayText;

    return Container(
      decoration: screenDecoration(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Skin.screenContentRadius),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _PlayIndicator(playing: c.playing),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: c.timeRemaining
                        ? 'Show elapsed time'
                        : 'Show remaining time',
                    waitDuration: const Duration(milliseconds: 450),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: c.toggleTimeDisplay,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: SevenSegmentDisplay(text: timeText, height: 42),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MarqueeText(
                          text: title,
                          resetKey: '${c.currentTrack?.id}|${c.currentIndex}',
                          style: SkinText.white(17.5)
                              .copyWith(letterSpacing: 0.1),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c.lastError ?? c.radioStatusText ?? c.infoLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'BarlowSemiCondensed',
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: c.lastError != null ? Skin.red : Skin.teal,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Spacer(),
              SpectrumVisualizer(
                playing: c.playing,
                width: 236,
                height: 58,
                spectrum: c.spectrum,
                mode: c.visualizerMode,
                style: c.visualizerStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayIndicator extends StatelessWidget {
  final bool playing;

  const _PlayIndicator({required this.playing});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(15, 19),
      painter: _PlayIndicatorPainter(playing, palette: Skin.palette),
    );
  }
}

class _PlayIndicatorPainter extends CustomPainter {
  final bool playing;
  final SkinPalette palette;

  _PlayIndicatorPainter(this.playing, {required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(1, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(1, size.height)
      ..close();
    if (playing) {
      canvas.drawPath(
        path,
        Paint()
          ..color = palette.green.withValues(alpha: 0.75)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [palette.greenGlow, palette.green],
          ).createShader(Offset.zero & size),
      );
    } else {
      canvas.drawPath(path, Paint()..color = palette.greenDim);
    }
  }

  @override
  bool shouldRepaint(covariant _PlayIndicatorPainter old) =>
      old.playing != playing || old.palette != palette;
}

class _ControlsRow extends StatelessWidget {
  final PlayerController c;

  const _ControlsRow({required this.c});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          _transport(SkinIconType.prev, c.previous, 'Previous'),
          _transport(SkinIconType.play, c.playOrResume, 'Play'),
          _transport(SkinIconType.pause, c.pause, 'Pause'),
          _transport(SkinIconType.stop, c.stop, 'Stop'),
          _transport(SkinIconType.next, c.next, 'Next'),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: SkinButton(
              width: 50,
              height: 44,
              tooltip: 'Eject / open files',
              onTap: () => ejectPickFiles(context, c),
              child: const SkinIcon(SkinIconType.eject, size: 21),
            ),
          ),
          const SizedBox(width: 8),
          _smallToggle(
            SkinIconType.crossfade,
            c.crossfade,
            c.toggleCrossfade,
            c.crossfade
                ? 'Crossfade: on (${c.crossfadeSeconds}s)'
                : 'Crossfade: off (${c.crossfadeSeconds}s)',
          ),
          const SizedBox(width: 4),
          _smallToggle(
            SkinIconType.shuffle,
            c.shuffle,
            c.toggleShuffle,
            'Shuffle',
          ),
          const SizedBox(width: 4),
          _smallToggle(
            c.repeat == LoopMode.one
                ? SkinIconType.repeatOne
                : SkinIconType.repeat,
            c.repeat != LoopMode.off,
            c.cycleRepeat,
            c.repeat == LoopMode.one
                ? 'Repeat: one'
                : c.repeat == LoopMode.all
                ? 'Repeat: all'
                : 'Repeat: off',
          ),
          const Spacer(),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showAbout(context),
            child: Tooltip(
              message: 'About amplayer',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: const SizedBox(
                  width: 52,
                  height: 56,
                  child: Center(child: SkinIcon(SkinIconType.logo, size: 48)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transport(SkinIconType icon, VoidCallback onTap, String tip) {
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: SkinButton(
        width: 46,
        height: 44,
        onTap: onTap,
        tooltip: tip,
        child: SkinIcon(icon, size: 20),
      ),
    );
  }

  Widget _smallToggle(
    SkinIconType icon,
    bool active,
    VoidCallback onTap,
    String tip,
  ) {
    return SkinButton(
      width: 40,
      height: 28,
      active: active,
      onTap: onTap,
      tooltip: tip,
      child: SkinIcon(
        icon,
        size: 18,
        color: active ? Skin.green : Skin.onButton,
      ),
    );
  }
}

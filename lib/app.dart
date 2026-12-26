import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'services/window_fit.dart';
import 'skin.dart';
import 'state/player_controller.dart';
import 'widgets/equalizer_window.dart';
import 'widgets/keyboard_shortcuts.dart';
import 'widgets/main_window.dart';
import 'widgets/playlist_window.dart';
import 'widgets/track_notifier.dart';

class AmplayerApp extends StatelessWidget {
  final PlayerController controller;
  final DesktopWindowFitter? windowFitter;

  const AmplayerApp({super.key, required this.controller, this.windowFitter});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'amplayer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Skin.screenMid,
        fontFamily: 'BarlowSemiCondensed',
        useMaterial3: true,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: Skin.textLight,
          selectionColor: Skin.blueHi.withValues(alpha: 0.35),
        ),
      ),
      home: PlayerHome(controller: controller, windowFitter: windowFitter),
    );
  }
}

/// Hosts the three Winamp3 panels and auto-adapts the whole stage to any
/// screen: desktop window resize, Android phones/tablets, portrait or
/// landscape. The stage is laid out at a fixed 2x "remaster" resolution and
/// uniformly scaled to fit, so text and vectors stay crisp and nothing
/// overflows.
class PlayerHome extends StatefulWidget {
  final PlayerController controller;
  final DesktopWindowFitter? windowFitter;

  const PlayerHome({super.key, required this.controller, this.windowFitter});

  @override
  State<PlayerHome> createState() => _PlayerHomeState();
}

class _PlayerHomeState extends State<PlayerHome> {
  bool? _fittedShowEq;
  bool? _fittedShowPlaylist;
  Size? _fittedContentSize;
  String? _lastOutputNotice;

  @override
  void initState() {
    super.initState();
    _lastOutputNotice = widget.controller.outputDevices.notice;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant PlayerHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _lastOutputNotice = widget.controller.outputDevices.notice;
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  /// Surfaces output-device fallback/failure states (e.g. the selected device
  /// was unplugged) without blocking playback.
  void _onControllerChanged() {
    final notice = widget.controller.outputDevices.notice;
    if (notice == _lastOutputNotice) return;
    _lastOutputNotice = notice;
    if (notice == null || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Skin.menuBg,
          duration: const Duration(seconds: 3),
          content: Text(
            notice,
            style: TextStyle(
              fontFamily: 'BarlowSemiCondensed',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Skin.textLight,
            ),
          ),
        ),
      );
    });
  }

  void _fitDesktopWindow(PlayerController c, Size contentSize) {
    final fitter = widget.windowFitter;
    if (fitter == null) return;
    if (defaultTargetPlatform == TargetPlatform.android) return;
    final panelsChanged =
        _fittedShowEq != c.showEq || _fittedShowPlaylist != c.showPlaylist;
    final sizeChanged = _fittedContentSize != contentSize;
    if (!panelsChanged && !sizeChanged) return;
    _fittedShowEq = c.showEq;
    _fittedShowPlaylist = c.showPlaylist;
    _fittedContentSize = contentSize;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      fitter.fit(
        contentSize: contentSize,
        stageWidth: kStageWidth,
        showEq: c.showEq,
        showPlaylist: c.showPlaylist,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final isAndroid = defaultTargetPlatform == TargetPlatform.android;
        final scaffold = Scaffold(
            backgroundColor: Skin.screenMid,
            body: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.25),
                  radius: 1.15,
                  colors: Skin.appBg,
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
              child: SafeArea(
                child: MediaQuery.withNoTextScaling(
                  child: Padding(
                    // Desktop panels should touch the window edges (no dark
                    // frame around the skin); Android keeps a small gutter for
                    // rounded screen corners.
                    padding: EdgeInsets.all(isAndroid ? 6 : 0),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        _fitDesktopWindow(c, constraints.biggest);
                        final landscape =
                            constraints.maxWidth > constraints.maxHeight;
                        // Android landscape: use two columns so the panels stay
                        // large and legible instead of shrinking to fit height.
                        final useColumns = isAndroid && landscape;

                        // Desktop with playlist: the playlist editor absorbs
                        // any extra height, so dragging the bottom edge only
                        // grows the playlist and no letterboxing appears.
                        // Always fit the width; if the window is briefly too
                        // wide for the minimum playlist height, clip the
                        // bottom instead of showing side bars.
                        if (!isAndroid && c.showPlaylist) {
                          const stageWidth = kStageWidth;
                          final scale = constraints.maxWidth / stageWidth;
                          final designHeight = constraints.maxHeight / scale;
                          final minStageHeight =
                              fixedStageHeight(showEq: c.showEq) +
                              kPlaylistChromeHeight;
                          final stageHeight = math.max(
                            designHeight,
                            minStageHeight,
                          );
                          return ClipRect(
                            child: SizedBox.expand(
                              child: FittedBox(
                                fit: BoxFit.fitWidth,
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                  width: stageWidth,
                                  height: stageHeight,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.max,
                                    children: [
                                      MainWindow(c: c),
                                      if (c.showEq) EqualizerWindow(c: c),
                                      Expanded(
                                        child: PlaylistWindow(
                                          c: c,
                                          expand: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        // Android portrait: scale the stage to the full width
                        // and let the playlist editor grow to fill the
                        // remaining height so the skin fills the window edge
                        // to edge (no letterboxing).
                        if (!useColumns && !landscape && isAndroid) {
                          const stageWidth = kStageWidth;
                          // Natural height of the three stacked panels at
                          // design scale; below this the plain contain fit is
                          // used.
                          const naturalHeight = 800.0;
                          final scale = constraints.maxWidth / stageWidth;
                          final designHeight = constraints.maxHeight / scale;
                          if (designHeight > naturalHeight + 24) {
                            return SizedBox.expand(
                              child: FittedBox(
                                fit: BoxFit.contain,
                                alignment: Alignment.center,
                                child: SizedBox(
                                  width: stageWidth,
                                  height: designHeight,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.max,
                                    children: [
                                      MainWindow(c: c),
                                      if (c.showEq) EqualizerWindow(c: c),
                                      if (c.showPlaylist)
                                        Expanded(
                                          child: PlaylistWindow(
                                            c: c,
                                            expand: true,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }
                        }

                        final Widget stage;
                        if (useColumns) {
                          stage = Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  MainWindow(c: c),
                                  if (c.showPlaylist) PlaylistWindow(c: c),
                                ],
                              ),
                              if (c.showEq) EqualizerWindow(c: c),
                            ],
                          );
                        } else {
                          stage = Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MainWindow(c: c),
                              if (c.showEq) EqualizerWindow(c: c),
                              if (c.showPlaylist) PlaylistWindow(c: c),
                            ],
                          );
                        }

                        return SizedBox.expand(
                          child: FittedBox(
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                            child: stage,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        return AppShortcuts(
          c: c,
          child: Stack(
            children: [
              scaffold,
              Positioned.fill(
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: TrackNotifierOverlay(
                        notice: c.trackNotice,
                        onDismiss: c.dismissTrackNotice,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

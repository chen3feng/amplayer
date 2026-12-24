import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'state/player_controller.dart';
import 'widgets/equalizer_window.dart';
import 'widgets/keyboard_shortcuts.dart';
import 'widgets/main_window.dart';
import 'widgets/playlist_window.dart';

class AmplayerApp extends StatelessWidget {
  final PlayerController controller;

  const AmplayerApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'amplayer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101317),
        fontFamily: 'BarlowSemiCondensed',
        useMaterial3: true,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: Colors.white,
          selectionColor: Color(0x553F6FFF),
        ),
      ),
      home: PlayerHome(controller: controller),
    );
  }
}

/// Hosts the three Winamp3 panels and auto-adapts the whole stage to any
/// screen: desktop window resize, Android phones/tablets, portrait or
/// landscape. The stage is laid out at a fixed 2x "remaster" resolution and
/// uniformly scaled to fit, so text and vectors stay crisp and nothing
/// overflows.
class PlayerHome extends StatelessWidget {
  final PlayerController controller;

  const PlayerHome({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final c = controller;
        final isAndroid = defaultTargetPlatform == TargetPlatform.android;
        return AppShortcuts(
          c: c,
          child: Scaffold(
            backgroundColor: const Color(0xFF0C0E11),
            body: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.25),
                  radius: 1.15,
                  colors: [
                    Color(0xFF272C35),
                    Color(0xFF12151A),
                    Color(0xFF08090B),
                  ],
                  stops: [0.0, 0.55, 1.0],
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
                        final landscape =
                            constraints.maxWidth > constraints.maxHeight;
                        // Android landscape: use two columns so the panels stay
                        // large and legible instead of shrinking to fit height.
                        final useColumns = isAndroid && landscape;

                        // Portrait: scale the stage to the full width and let the
                        // playlist editor grow to fill the remaining height so the
                        // skin fills the window edge to edge (no letterboxing).
                        if (!useColumns &&
                            !landscape &&
                            (isAndroid || c.showPlaylist)) {
                          const stageWidth = 550.0;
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
          ),
        );
      },
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../skin.dart';
import '../state/player_controller.dart';
import 'actions.dart';
import 'skin_icons.dart';
import 'skin_widgets.dart';

/// Equalizer window: ON / AUTO toggles, response graph, PRESETS menu,
/// preamp fader and ten frequency band faders.
///
/// Clicking the panel focuses it and enables the Winamp equalizer keys:
/// `1`–`0` raise bands 1–10, `Q`–`P` lower them, `` ` `` / `Tab` raise / lower
/// the preamp, `N` toggles ON, `A` toggles AUTO and `S` opens the preset list.
/// Clicking elsewhere returns focus to the main window shortcuts.
class EqualizerWindow extends StatefulWidget {
  final PlayerController c;

  /// When true the equalizer is collapsed to its title bar.
  final bool shaded;

  const EqualizerWindow({super.key, required this.c, this.shaded = false});

  @override
  State<EqualizerWindow> createState() => _EqualizerWindowState();
}

class _EqualizerWindowState extends State<EqualizerWindow> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'equalizer');
  bool _focused = false;

  static const List<LogicalKeyboardKey> _raiseBandKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
    LogicalKeyboardKey.digit0,
  ];

  static const List<LogicalKeyboardKey> _lowerBandKeys = [
    LogicalKeyboardKey.keyQ,
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyE,
    LogicalKeyboardKey.keyR,
    LogicalKeyboardKey.keyT,
    LogicalKeyboardKey.keyY,
    LogicalKeyboardKey.keyU,
    LogicalKeyboardKey.keyI,
    LogicalKeyboardKey.keyO,
    LogicalKeyboardKey.keyP,
  ];

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Map<ShortcutActivator, VoidCallback> _eqBindings(BuildContext context) {
    final c = widget.c;
    return {
      for (var i = 0; i < _raiseBandKeys.length; i++)
        SingleActivator(_raiseBandKeys[i]): () =>
            c.setBand(i, c.eqBands[i] + 1),
      for (var i = 0; i < _lowerBandKeys.length; i++)
        SingleActivator(_lowerBandKeys[i]): () =>
            c.setBand(i, c.eqBands[i] - 1),
      const SingleActivator(LogicalKeyboardKey.backquote): () =>
          c.setPreamp(c.preamp + 1),
      const SingleActivator(LogicalKeyboardKey.tab): () =>
          c.setPreamp(c.preamp - 1),
      const SingleActivator(LogicalKeyboardKey.keyN): c.toggleEqEnabled,
      const SingleActivator(LogicalKeyboardKey.keyA): c.toggleEqAuto,
      const SingleActivator(LogicalKeyboardKey.keyS): () =>
          showEqPresetsDialog(context, c),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final isDesktop = defaultTargetPlatform != TargetPlatform.android;
    return CallbackShortcuts(
      bindings: _eqBindings(context),
      child: Focus(
        focusNode: _focusNode,
        onFocusChange: (focused) {
          if (focused != _focused && mounted) {
            setState(() => _focused = focused);
          }
        },
        child: TapRegion(
          onTapOutside: (_) {
            if (_focusNode.hasFocus) _focusNode.unfocus();
          },
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _focusNode.requestFocus(),
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Skin.windowRadius),
                border: Border.all(
                  color: _focused
                      ? Skin.blueHi.withValues(alpha: 0.75)
                      : Colors.transparent,
                  width: 1,
                ),
              ),
              child: WinampWindow(
                title: 'EQUALIZER',
                showGrip: true,
                shaded: widget.shaded,
                leading: [
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: SkinButton(
                      width: 26,
                      height: 26,
                      onTap: null,
                      child: SkinIcon(SkinIconType.window, size: 14),
                    ),
                  ),
                ],
                trailing: [
                  _presetMenu(
                    context,
                    c,
                    tooltip: 'Presets (current: ${c.eqPresetName})',
                    child: SkinButton(
                      width: 26,
                      height: 26,
                      child: const SkinIcon(SkinIconType.maximize, size: 14),
                    ),
                  ),
                  const SizedBox(width: 2),
                  if (isDesktop) shadeButton(widget.shaded, c.toggleEqShade),
                  titleButton(
                    SkinIconType.close,
                    c.toggleEqWindow,
                    tooltip: 'Hide equalizer',
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            _ledToggle(
                              'ON',
                              c.eqEnabled,
                              c.toggleEqEnabled,
                              width: 58,
                            ),
                            const SizedBox(width: 6),
                            _ledToggle(
                              'AUTO',
                              c.eqAuto,
                              c.toggleEqAuto,
                              width: 72,
                            ),
                            const Spacer(),
                            Container(
                              width: 196,
                              height: 52,
                              decoration: insetDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Skin.eqGraphBg[0],
                                    Skin.eqGraphBg[1],
                                  ],
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  Skin.insetContentRadius,
                                ),
                                child: CustomPaint(
                                  painter: EqGraphPainter(
                                    bands: c.eqBands,
                                    preamp: c.preamp,
                                    enabled: c.eqEnabled,
                                  ),
                                ),
                              ),
                            ),
                            const Spacer(),
                            _presetMenu(
                              context,
                              c,
                              tooltip: 'Presets (current: ${c.eqPresetName})',
                              child: SkinButton(
                                width: 92,
                                height: 28,
                                child: Text(
                                  'PRESETS',
                                  style: SkinText.button(14),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _preampBlock(c),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i < kEqBandLabels.length; i++)
                                  _bandColumn(c, i),
                              ],
                            ),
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
      ),
    );
  }

  Widget _presetMenu(
    BuildContext context,
    PlayerController c, {
    required String tooltip,
    required Widget child,
  }) {
    return skinMenu(
      tooltip: tooltip,
      child: child,
      itemBuilder: (context) => [
        for (final p in kEqPresets)
          skinMenuItem(
            'preset:${p.name}',
            p.name,
            checked: p.name == c.eqPresetName,
          ),
        if (c.userPresets.isNotEmpty) ...[
          const PopupMenuDivider(height: 8),
          for (final p in c.userPresets)
            skinMenuItem(
              'user:${p.name}',
              p.name,
              checked: p.name == c.eqPresetName,
            ),
        ],
        const PopupMenuDivider(height: 8),
        skinMenuItem('save_preset', 'Save preset...'),
        skinMenuItem('import_eqf', 'Import .eqf...'),
        skinMenuItem('export_eqf', 'Export .eqf...'),
        skinMenuItem(
          'delete_preset',
          'Delete preset...',
          enabled: c.userPresets.isNotEmpty,
        ),
      ],
      onSelected: (value) async {
        if (value.startsWith('preset:')) {
          c.applyPreset(value.substring('preset:'.length));
        } else if (value.startsWith('user:')) {
          c.applyUserPreset(value.substring('user:'.length));
        } else {
          switch (value) {
            case 'save_preset':
              await showSaveEqPresetDialog(context, c);
              break;
            case 'import_eqf':
              await importEqfFile(context, c);
              break;
            case 'export_eqf':
              await exportEqfFile(c);
              break;
            case 'delete_preset':
              await showDeleteEqPresetDialog(context, c);
              break;
          }
        }
      },
    );
  }

  Widget _ledToggle(
    String label,
    bool value,
    VoidCallback onTap, {
    double width = 58,
  }) {
    return SkinButton(
      width: width,
      height: 28,
      active: value,
      onTap: onTap,
      tooltip: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GreenLed(on: value, size: 10),
          const SizedBox(width: 5),
          Text(label, style: SkinText.button(14)),
        ],
      ),
    );
  }

  Widget _preampBlock(PlayerController c) {
    return SizedBox(
      width: 104,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 32,
                height: 104,
                child: VerticalSlider(
                  value: c.preamp,
                  min: -20,
                  max: 20,
                  onChanged: c.setPreamp,
                  enabled: c.eqEnabled,
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                height: 104,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('+20db', style: _dbStyle),
                    Text('+0db', style: _dbStyle),
                    Text('-20db', style: _dbStyle),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('PREAMP', style: SkinText.label(13)),
        ],
      ),
    );
  }

  Widget _bandColumn(PlayerController c, int i) {
    return SizedBox(
      width: 40,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 32,
            height: 104,
            child: VerticalSlider(
              value: c.eqBands[i],
              min: -20,
              max: 20,
              onChanged: (v) => c.setBand(i, v),
              enabled: c.eqEnabled,
            ),
          ),
          const SizedBox(height: 6),
          Text(kEqBandLabels[i], style: SkinText.label(13)),
        ],
      ),
    );
  }
}

TextStyle get _dbStyle => TextStyle(
  fontFamily: 'BarlowSemiCondensed',
  fontSize: 13,
  fontWeight: FontWeight.w700,
  color: Skin.gold,
  height: 1.0,
  letterSpacing: 0.2,
  shadows: const [
    Shadow(color: Color(0x88000000), offset: Offset(0, 1), blurRadius: 1),
  ],
);

/// Green grid with a glowing response curve reflecting the current bands.
class EqGraphPainter extends CustomPainter {
  final List<double> bands;
  final double preamp;
  final bool enabled;
  final SkinPalette palette;

  EqGraphPainter({
    required this.bands,
    required this.preamp,
    required this.enabled,
    SkinPalette? palette,
  }) : palette = palette ?? Skin.palette;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final gridPaint = Paint()
      ..color = palette.eqGrid
      ..strokeWidth = 1
      ..isAntiAlias = true;
    final gridBright = Paint()
      ..color = palette.eqGridBright
      ..strokeWidth = 1
      ..isAntiAlias = true;

    // Horizontal grid lines
    for (final f in const [1 / 3, 2 / 3]) {
      canvas.drawLine(
        Offset(0, h * f),
        Offset(w, h * f),
        f == 0.5 ? gridBright : gridPaint,
      );
    }
    canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), gridBright);

    // Vertical grid lines
    final cols = 10;
    for (var i = 1; i < cols; i++) {
      final x = w * i / cols;
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
    }

    // Response curve
    final points = <Offset>[];
    for (var i = 0; i < bands.length; i++) {
      final v = (preamp + bands[i]).clamp(-20.0, 20.0);
      final x = w * (i + 0.5) / bands.length;
      final y = h / 2 - (v / 20.0) * (h / 2 - 4);
      points.add(Offset(x, y));
    }
    // Extend flat to the edges.
    points.insert(0, Offset(0, points.first.dy));
    points.add(Offset(w, points.last.dy));

    final path = _smoothPath(points);
    final color = enabled ? palette.green : palette.eqCurveDisabled;

    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: enabled ? 0.45 : 0.2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true,
    );

    if (enabled) {
      final dot = Paint()..color = palette.eqCurveDot;
      for (var i = 1; i < points.length - 1; i++) {
        canvas.drawCircle(points[i], 1.6, dot);
      }
    }
  }

  Path _smoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length - 1; i++) {
      final p = pts[i];
      final next = pts[i + 1];
      final mid = Offset((p.dx + next.dx) / 2, (p.dy + next.dy) / 2);
      path.quadraticBezierTo(p.dx, p.dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  @override
  bool shouldRepaint(covariant EqGraphPainter old) {
    if (old.enabled != enabled ||
        old.preamp != preamp ||
        old.palette != palette) {
      return true;
    }
    if (old.bands.length != bands.length) return true;
    for (var i = 0; i < bands.length; i++) {
      if (old.bands[i] != bands[i]) return true;
    }
    return false;
  }
}

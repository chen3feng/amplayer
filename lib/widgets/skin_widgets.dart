import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../skin.dart';
import 'skin_icons.dart';

/// Raised, beveled button with press feedback.
class SkinButton extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget? child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final bool active;
  final String? tooltip;

  const SkinButton({
    super.key,
    this.onTap,
    this.child,
    this.width,
    this.height,
    this.padding = EdgeInsets.zero,
    this.active = false,
    this.tooltip,
  });

  @override
  State<SkinButton> createState() => _SkinButtonState();
}

class _SkinButtonState extends State<SkinButton> {
  bool _down = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final pressed = _down || widget.active;
    final surface = Container(
      width: widget.width,
      height: widget.height,
      padding: widget.padding,
      alignment: Alignment.center,
      decoration: raisedDecoration(pressed: pressed),
      foregroundDecoration: _hover && !pressed && widget.onTap != null
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(Skin.buttonRadius),
              color: const Color(0x1FFFFFFF),
            )
          : null,
      child: widget.child == null
          ? null
          : Transform.translate(
              offset: Skin.style.isClassic && pressed
                  ? const Offset(1, 1)
                  : Offset.zero,
              child: FittedBox(fit: BoxFit.scaleDown, child: widget.child),
            ),
    );

    // Without an onTap (e.g. a SkinButton used as the child of a
    // PopupMenuButton) do not install a tap recognizer, otherwise it would
    // win the gesture arena and swallow the parent's tap.
    Widget box = widget.onTap == null
        ? surface
        : MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => setState(() => _down = true),
              onTapUp: (_) {
                setState(() => _down = false);
                widget.onTap!.call();
              },
              onTapCancel: () => setState(() => _down = false),
              child: surface,
            ),
          );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      box = Tooltip(
        message: widget.tooltip!,
        waitDuration: const Duration(milliseconds: 450),
        child: box,
      );
    }
    return box;
  }
}

/// Small green status LED.
class GreenLed extends StatelessWidget {
  final bool on;
  final double size;

  const GreenLed({super.key, required this.on, this.size = 10});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.24),
        color: on ? Skin.green : Skin.greenDim,
        border: Border.all(
          color: on ? Skin.ledBorderOn : Skin.ledBorderOff,
          width: 1,
        ),
        boxShadow: on
            ? [
                BoxShadow(
                  color: Skin.green.withValues(alpha: 0.8),
                  blurRadius: size * 0.7,
                  spreadRadius: 0.5,
                ),
              ]
            : null,
      ),
    );
  }
}

/// Title bar with a dark plaque, gold rules and window buttons.
class TitleBar extends StatelessWidget {
  final String title;
  final List<Widget> leading;
  final List<Widget> trailing;

  const TitleBar({
    super.key,
    required this.title,
    this.leading = const [],
    this.trailing = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      decoration: Skin.titleBarDecoration,
      child: Row(
        children: [
          const SizedBox(width: 2),
          ...leading,
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Container(
                height: 24,
                decoration: Skin.titleInnerDecoration,
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    Expanded(child: _goldRule(toRight: true)),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            title,
                            maxLines: 1,
                            softWrap: false,
                            style: SkinText.title(15),
                          ),
                        ),
                      ),
                    ),
                    Expanded(child: _goldRule(toRight: false)),
                    const SizedBox(width: 10),
                  ],
                ),
              ),
            ),
          ),
          ...trailing,
          const SizedBox(width: 2),
        ],
      ),
    );
  }
}

Widget _goldRule({required bool toRight}) {
  if (Skin.style.isClassic) {
    final p = Skin.palette;
    return Container(
      height: 7,
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: Color.lerp(p.windowEdge, p.bevelDark, 0.6),
        borderRadius: BorderRadius.circular(1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(1.2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ColoredBox(color: p.titleRule)),
            Expanded(
              child: ColoredBox(color: Colors.white.withValues(alpha: 0.95)),
            ),
            Expanded(
              child: ColoredBox(
                color: Color.lerp(p.goldDark, p.windowEdge, 0.35)!,
              ),
            ),
            Expanded(
              child: ColoredBox(
                color: Color.lerp(p.titleRule, p.goldBright, 0.45)!,
              ),
            ),
            Expanded(child: ColoredBox(color: p.titleRule)),
          ],
        ),
      ),
    );
  }
  return Container(
    height: 3,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(1.5),
      gradient: LinearGradient(
        colors: toRight
            ? [
                Skin.titleRule.withValues(alpha: 0),
                Skin.titleRule,
                Skin.titleRuleBright,
              ]
            : [
                Skin.titleRuleBright,
                Skin.titleRule,
                Skin.titleRule.withValues(alpha: 0),
              ],
      ),
    ),
  );
}

/// Standard 26x26 title-bar icon button.
Widget titleButton(
  SkinIconType icon,
  VoidCallback? onTap, {
  String? tooltip,
  Color? color,
}) {
  return Padding(
    padding: const EdgeInsets.only(right: 2),
    child: SkinButton(
      width: 26,
      height: 26,
      onTap: onTap,
      tooltip: tooltip,
      child: SkinIcon(icon, size: 14, color: color ?? Skin.onButton),
    ),
  );
}

/// Title-bar windowshade toggle: points down when expanded, up when shaded.
Widget shadeButton(bool shaded, VoidCallback? onTap) {
  return Padding(
    padding: const EdgeInsets.only(right: 2),
    child: SkinButton(
      width: 26,
      height: 26,
      active: shaded,
      onTap: onTap,
      tooltip: shaded ? 'Unshade' : 'Windowshade',
      child: RotatedBox(
        quarterTurns: shaded ? 2 : 0,
        child: const SkinIcon(SkinIconType.arrowDown, size: 12),
      ),
    ),
  );
}

/// Outer window chrome shared by all three Winamp3 panels.
class WinampWindow extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> leading;
  final List<Widget> trailing;
  final bool showGrip;

  /// When true the body expands to fill the height given by the parent.
  final bool expand;

  /// When true only the title bar is shown (classic windowshade mode).
  final bool shaded;

  const WinampWindow({
    super.key,
    required this.title,
    required this.child,
    this.leading = const [],
    this.trailing = const [],
    this.showGrip = false,
    this.expand = false,
    this.shaded = false,
  });

  @override
  Widget build(BuildContext context) {
    final expanded = expand && !shaded;
    return Container(
      width: 550,
      clipBehavior: Clip.antiAlias,
      decoration: Skin.windowDecoration,
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          Column(
            mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TitleBar(title: title, leading: leading, trailing: trailing),
              if (!shaded) expanded ? Expanded(child: child) : child,
            ],
          ),
          if (showGrip && !shaded)
            Positioned(
              right: 2,
              bottom: 2,
              child: IgnorePointer(
                child: SkinIcon(
                  SkinIconType.grip,
                  size: 16,
                  color: Skin.textDim.withValues(alpha: 0.6),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Builds a skinned popup menu anchored to [child].
PopupMenuButton<String> skinMenu({
  required Widget child,
  required List<PopupMenuEntry<String>> Function(BuildContext) itemBuilder,
  required ValueChanged<String> onSelected,
  String tooltip = '',
}) {
  return PopupMenuButton<String>(
    tooltip: tooltip,
    padding: EdgeInsets.zero,
    position: PopupMenuPosition.under,
    color: Skin.menuBg,
    surfaceTintColor: Colors.transparent,
    elevation: 8,
    shape: Skin.menuShape,
    itemBuilder: itemBuilder,
    onSelected: onSelected,
    child: child,
  );
}

PopupMenuItem<String> skinMenuItem(
  String value,
  String label, {
  bool checked = false,
  bool enabled = true,
  double height = 34,
}) {
  return PopupMenuItem<String>(
    value: value,
    height: height,
    enabled: enabled,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      children: [
        SizedBox(
          width: 20,
          child: checked
              ? Text(
                  '•',
                  style: TextStyle(color: Skin.gold, fontSize: 18, height: 1.0),
                )
              : null,
        ),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'BarlowSemiCondensed',
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: enabled ? Skin.textLight : Skin.textDim,
              height: 1.1,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Horizontal seek slider with a chunky metallic thumb.
class SeekBar extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChangeEnd;

  /// Called when the mouse wheel is scrolled over the bar; the delta is
  /// positive to seek forward and negative to seek backward.
  final ValueChanged<Duration>? onSeekRelative;
  final bool enabled;

  const SeekBar({
    super.key,
    required this.value,
    required this.onChangeEnd,
    this.onSeekRelative,
    this.enabled = true,
  });

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _drag;
  double _width = 0;

  void _update(Offset local) {
    if (_width <= 0) return;
    const knobW = 30.0;
    final f = ((local.dx - knobW / 2) / (_width - knobW)).clamp(0.0, 1.0);
    setState(() => _drag = f);
  }

  void _commit() {
    final f = _drag;
    if (f == null) return;
    setState(() => _drag = null);
    widget.onChangeEnd(f);
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!widget.enabled || widget.onSeekRelative == null) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      widget.onSeekRelative!(Duration(seconds: dy < 0 ? 5 : -5));
    });
  }

  @override
  Widget build(BuildContext context) {
    final display = (_drag ?? widget.value).clamp(0.0, 1.0);
    return Listener(
      onPointerSignal: _onPointerSignal,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              if (!widget.enabled) return;
              _update(d.localPosition);
              _commit();
            },
            onHorizontalDragStart: (d) {
              if (widget.enabled) _update(d.localPosition);
            },
            onHorizontalDragUpdate: (d) {
              if (widget.enabled) _update(d.localPosition);
            },
            onHorizontalDragEnd: (_) => _commit(),
            onHorizontalDragCancel: _commit,
            child: SizedBox(
              width: double.infinity,
              height: 22,
              child: CustomPaint(
                size: Size(constraints.maxWidth, 22),
                painter: _SeekBarPainter(
                  display,
                  enabled: widget.enabled,
                  palette: Skin.palette,
                  style: Skin.style,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SeekBarPainter extends CustomPainter {
  final double value;
  final bool enabled;
  final SkinPalette palette;
  final SkinStyle style;

  _SeekBarPainter(
    this.value, {
    required this.enabled,
    required this.palette,
    required this.style,
  });

  List<Color> _knobColors() => enabled
      ? palette.knobGradient
      : palette.knobGradient
            .map((c) => Color.lerp(c, palette.mutedFill[1], 0.35)!)
            .toList();

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final w = size.width;
    final classic = style.isClassic;
    final modern = style.isModern;

    // Groove
    final grooveRect = Rect.fromLTWH(
      0,
      cy - (classic ? 5 : 4),
      w,
      classic ? 10 : 8,
    );
    if (classic) {
      paintHardSurface(
        canvas,
        grooveRect,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: palette.seekGroove,
        ),
        border: palette.sliderGrooveBorder,
        highlight: palette.sliderHighlight,
        shadow: palette.windowEdge,
        inset: true,
      );
    } else {
      final grooveRRect = RRect.fromRectAndRadius(
        grooveRect,
        Radius.circular(modern ? 4 : 2),
      );
      canvas.drawRRect(
        grooveRRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: palette.seekGroove,
          ).createShader(grooveRect),
      );
      canvas.drawRRect(
        grooveRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = palette.sliderGrooveBorder,
      );
      canvas.drawLine(
        Offset(2, cy + 4.6),
        Offset(w - 2, cy + 4.6),
        Paint()
          ..color = palette.sliderHighlight.withValues(alpha: 0.8)
          ..strokeWidth = 1.2,
      );
    }

    // Played portion from the start to the thumb centre.
    const knobW = 30.0;
    final knobH = classic ? 14.0 : 22.0;
    final kx = value * (w - knobW);
    final fillW = (kx + knobW / 2).clamp(0.0, w);
    if (fillW > 2) {
      final fillH = classic ? 4.0 : 5.0;
      final fillRect = Rect.fromLTWH(1.5, cy - fillH / 2, fillW - 1.5, fillH);
      final fillRRect = RRect.fromRectAndRadius(
        fillRect,
        Radius.circular(classic ? 0 : (modern ? 3 : 2)),
      );
      canvas.drawRRect(
        fillRRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: enabled ? palette.seekFill : palette.seekFillDisabled,
          ).createShader(Rect.fromLTWH(0, cy - fillH / 2, w, fillH)),
      );
    }

    // Thumb
    final knobRect = Rect.fromLTWH(kx, cy - knobH / 2, knobW, knobH);
    if (classic) {
      paintHardSurface(
        canvas,
        knobRect,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _knobColors(),
          stops: const [0.0, 0.5, 1.0],
        ),
        border: palette.knobBorder,
        borderTopLeft: palette.goldBright,
        borderBottomRight: palette.knobBorder,
        highlight: palette.knobGripHighlight,
        shadow: palette.knobGrip,
        dropShadow: true,
      );
    } else {
      final knobRRect = RRect.fromRectAndRadius(
        knobRect,
        Radius.circular(modern ? 5 : 3),
      );
      canvas.drawRRect(
        knobRRect.shift(const Offset(0, 1.5)),
        Paint()
          ..color = const Color(0x77000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
      canvas.drawRRect(
        knobRRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: _knobColors(),
            stops: const [0.0, 0.5, 1.0],
          ).createShader(knobRect),
      );
      canvas.drawRRect(
        knobRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = palette.knobBorder,
      );
    }

    // Thumb grip lines
    if (classic) {
      final dark = Paint()
        ..color = palette.knobGrip
        ..strokeWidth = 1.5;
      final light = Paint()
        ..color = palette.knobGripHighlight
        ..strokeWidth = 1;
      final x1 = kx + 5;
      final x2 = kx + knobW - 5;
      canvas.drawLine(Offset(x1, cy), Offset(x2, cy), dark);
      canvas.drawLine(Offset(x1, cy - 2.5), Offset(x2, cy - 2.5), light);
      canvas.drawLine(Offset(x1, cy + 2.5), Offset(x2, cy + 2.5), light);
    } else {
      final gripPaint = Paint()
        ..color = palette.knobGrip
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(kx + 6, cy),
        Offset(kx + knobW - 6, cy),
        gripPaint,
      );
      canvas.drawLine(
        Offset(kx + 7, cy + 2.6),
        Offset(kx + knobW - 7, cy + 2.6),
        Paint()
          ..color = palette.knobGripHighlight.withValues(alpha: 0.8)
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SeekBarPainter old) =>
      old.value != value ||
      old.enabled != enabled ||
      old.palette != palette ||
      old.style != style;
}

/// Vertical equalizer fader.
class VerticalSlider extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final bool enabled;

  const VerticalSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = -20,
    this.max = 20,
    this.enabled = true,
  });

  @override
  State<VerticalSlider> createState() => _VerticalSliderState();
}

class _VerticalSliderState extends State<VerticalSlider> {
  double _height = 0;

  void _update(double dy) {
    if (_height <= 0) return;
    final knobH = Skin.style.isClassic ? 14.0 : 18.0;
    final t = (1 - ((dy - knobH / 2) / (_height - knobH))).clamp(0.0, 1.0);
    widget.onChanged(widget.min + t * (widget.max - widget.min));
  }

  @override
  Widget build(BuildContext context) {
    final t = ((widget.value - widget.min) / (widget.max - widget.min)).clamp(
      0.0,
      1.0,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        _height = constraints.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            if (widget.enabled) _update(d.localPosition.dy);
          },
          onVerticalDragStart: (d) {
            if (widget.enabled) _update(d.localPosition.dy);
          },
          onVerticalDragUpdate: (d) {
            if (widget.enabled) _update(d.localPosition.dy);
          },
          child: SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: CustomPaint(
              painter: _VSliderPainter(
                t: t,
                enabled: widget.enabled,
                palette: Skin.palette,
                style: Skin.style,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VSliderPainter extends CustomPainter {
  final double t;
  final bool enabled;
  final SkinPalette palette;
  final SkinStyle style;

  _VSliderPainter({
    required this.t,
    required this.enabled,
    required this.palette,
    required this.style,
  });

  List<Color> _knobColors() => enabled
      ? palette.knobGradient
      : palette.knobGradient
            .map((c) => Color.lerp(c, palette.mutedFill[1], 0.35)!)
            .toList();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final h = size.height;
    final classic = style.isClassic;
    final modern = style.isModern;

    // Recessed groove
    final grooveRect = Rect.fromLTWH(
      cx - (classic ? 3 : 4),
      4,
      classic ? 6 : 8,
      h - 8,
    );
    if (classic) {
      paintHardSurface(
        canvas,
        grooveRect,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: palette.sliderGroove,
          stops: const [0.0, 0.45, 0.75, 1.0],
        ),
        border: palette.scrollThumb,
        highlight: palette.sliderHighlight,
        shadow: palette.windowEdge,
        inset: true,
      );
    } else {
      final grooveRRect = RRect.fromRectAndRadius(
        grooveRect,
        Radius.circular(modern ? 4 : 4),
      );
      canvas.drawRRect(
        grooveRRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: palette.sliderGroove,
            stops: const [0.0, 0.45, 0.75, 1.0],
          ).createShader(grooveRect),
      );
      canvas.drawRRect(
        grooveRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = palette.sliderGrooveBorder,
      );
      // Right-side highlight next to the groove
      canvas.drawLine(
        Offset(cx + 6.2, 6),
        Offset(cx + 6.2, h - 6),
        Paint()
          ..color = palette.sliderHighlight.withValues(alpha: 0.8)
          ..strokeWidth = 1.2,
      );
    }

    // Thumb
    final knobW = classic ? 18.0 : 32.0;
    final knobH = classic ? 14.0 : 18.0;
    final ky = (1 - t) * (h - knobH);
    final knobRect = Rect.fromLTWH(cx - knobW / 2, ky, knobW, knobH);
    if (classic) {
      paintHardSurface(
        canvas,
        knobRect,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: _knobColors(),
          stops: const [0.0, 0.5, 1.0],
        ),
        border: palette.knobBorder,
        borderTopLeft: palette.goldBright,
        borderBottomRight: palette.knobBorder,
        highlight: palette.knobGripHighlight,
        shadow: palette.knobGrip,
        dropShadow: true,
      );
    } else {
      final knobRRect = RRect.fromRectAndRadius(
        knobRect,
        Radius.circular(modern ? 5 : 3),
      );
      canvas.drawRRect(
        knobRRect.shift(const Offset(0, 1.5)),
        Paint()
          ..color = const Color(0x77000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );
      canvas.drawRRect(
        knobRRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: _knobColors(),
            stops: const [0.0, 0.5, 1.0],
          ).createShader(knobRect),
      );
      canvas.drawRRect(
        knobRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = palette.knobBorder,
      );
    }

    // Grip lines on the thumb
    final midY = ky + knobH / 2;
    if (classic) {
      final dark = Paint()
        ..color = palette.knobGrip
        ..strokeWidth = 1.5;
      final light = Paint()
        ..color = palette.knobGripHighlight
        ..strokeWidth = 1;
      final x1 = cx - knobW / 2 + 4;
      final x2 = cx + knobW / 2 - 4;
      canvas.drawLine(Offset(x1, midY - 2), Offset(x2, midY - 2), dark);
      canvas.drawLine(Offset(x1, midY + 2), Offset(x2, midY + 2), dark);
      canvas.drawLine(Offset(x1, midY), Offset(x2, midY), light);
    } else {
      canvas.drawLine(
        Offset(cx - knobW / 2 + 5, midY),
        Offset(cx + knobW / 2 - 5, midY),
        Paint()
          ..color = palette.knobGrip
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        Offset(cx - knobW / 2 + 6, midY + 2.6),
        Offset(cx + knobW / 2 - 6, midY + 2.6),
        Paint()
          ..color = palette.knobGripHighlight.withValues(alpha: 0.8)
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VSliderPainter old) =>
      old.t != t ||
      old.enabled != enabled ||
      old.palette != palette ||
      old.style != style;
}

/// Compact horizontal volume slider for the main window.
class VolumeSlider extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;
  final bool muted;
  final bool enabled;

  const VolumeSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.muted = false,
    this.enabled = true,
  });

  @override
  State<VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<VolumeSlider> {
  double _width = 0;

  void _update(Offset local) {
    if (_width <= 0 || !widget.enabled) return;
    const knobW = 12.0;
    final f = ((local.dx - knobW / 2) / (_width - knobW)).clamp(0.0, 1.0);
    widget.onChanged(f.toDouble());
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !widget.enabled) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final next = (widget.value + (dy < 0 ? 0.05 : -0.05)).clamp(0.0, 1.0);
      widget.onChanged(next.toDouble());
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.muted ? 0.0 : widget.value.clamp(0.0, 1.0).toDouble();
    return Listener(
      onPointerSignal: _onPointerSignal,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _update(d.localPosition),
            onHorizontalDragStart: (d) => _update(d.localPosition),
            onHorizontalDragUpdate: (d) => _update(d.localPosition),
            child: SizedBox(
              height: 22,
              child: CustomPaint(
                painter: _VolumeSliderPainter(
                  v,
                  muted: widget.muted,
                  palette: Skin.palette,
                  style: Skin.style,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _VolumeSliderPainter extends CustomPainter {
  final double value;
  final bool muted;
  final SkinPalette palette;
  final SkinStyle style;

  _VolumeSliderPainter(
    this.value, {
    required this.muted,
    required this.palette,
    required this.style,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final w = size.width;
    const knobW = 12.0;
    const knobH = 16.0;
    final classic = style.isClassic;
    final modern = style.isModern;

    // Recessed groove
    final groove = Rect.fromLTWH(0, cy - 3, w, 6);
    if (classic) {
      paintHardSurface(
        canvas,
        groove,
        color: palette.volumeGroove,
        border: palette.volumeGrooveBorder,
        highlight: palette.sliderHighlight,
        shadow: palette.windowEdge,
        inset: true,
      );
    } else {
      final gr = RRect.fromRectAndRadius(
        groove,
        Radius.circular(modern ? 4 : 2),
      );
      canvas.drawRRect(gr, Paint()..color = palette.volumeGroove);
      canvas.drawRRect(
        gr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = palette.volumeGrooveBorder,
      );
    }

    // Level fill
    final fillW = (w - knobW) * value + knobW / 2;
    if (fillW > 1) {
      final fr = RRect.fromRectAndRadius(
        Rect.fromLTWH(1, cy - 2, fillW - 1, 4),
        Radius.circular(classic ? 0 : (modern ? 2 : 1.5)),
      );
      canvas.drawRRect(
        fr,
        Paint()
          ..shader = LinearGradient(
            colors: muted
                ? palette.mutedFill
                : [palette.greenDim, palette.green],
          ).createShader(Rect.fromLTWH(0, cy - 2, w, 4)),
      );
    }

    // Thumb
    final kx = value * (w - knobW);
    final knobRect = Rect.fromLTWH(kx, cy - knobH / 2, knobW, knobH);
    if (classic) {
      paintHardSurface(
        canvas,
        knobRect,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: palette.knobGradient,
          stops: const [0.0, 0.5, 1.0],
        ),
        border: palette.knobBorder,
        borderTopLeft: palette.goldBright,
        borderBottomRight: palette.knobBorder,
        highlight: palette.knobGripHighlight,
        shadow: palette.knobGrip,
        dropShadow: true,
      );
      final dark = Paint()
        ..color = palette.knobGrip
        ..strokeWidth = 1.2;
      final light = Paint()
        ..color = palette.knobGripHighlight
        ..strokeWidth = 1;
      for (final dx in const [3.5, 6.0, 8.5]) {
        canvas.drawLine(Offset(kx + dx, cy - 4), Offset(kx + dx, cy + 4), dark);
        canvas.drawLine(
          Offset(kx + dx + 1, cy - 4),
          Offset(kx + dx + 1, cy + 4),
          light,
        );
      }
    } else {
      final kr = RRect.fromRectAndRadius(
        knobRect,
        Radius.circular(modern ? 5 : 2),
      );
      canvas.drawRRect(
        kr.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color(0x77000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
      canvas.drawRRect(
        kr,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: palette.knobGradient,
            stops: const [0.0, 0.5, 1.0],
          ).createShader(knobRect),
      );
      canvas.drawRRect(
        kr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = palette.knobBorder,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VolumeSliderPainter old) =>
      old.value != value ||
      old.muted != muted ||
      old.palette != palette ||
      old.style != style;
}

/// Compact horizontal balance slider (-1 = left, 0 = center, +1 = right).
class BalanceSlider extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;
  final bool enabled;

  const BalanceSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  State<BalanceSlider> createState() => _BalanceSliderState();
}

class _BalanceSliderState extends State<BalanceSlider> {
  double _width = 0;

  void _update(Offset local) {
    if (_width <= 0 || !widget.enabled) return;
    const knobW = 12.0;
    final f = ((local.dx - knobW / 2) / (_width - knobW)).clamp(0.0, 1.0);
    widget.onChanged((f * 2 - 1).clamp(-1.0, 1.0).toDouble());
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !widget.enabled) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final next = (widget.value + (dy < 0 ? 0.05 : -0.05)).clamp(-1.0, 1.0);
      widget.onChanged(next.toDouble());
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value.clamp(-1.0, 1.0).toDouble();
    return Listener(
      onPointerSignal: _onPointerSignal,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _update(d.localPosition),
            onHorizontalDragStart: (d) => _update(d.localPosition),
            onHorizontalDragUpdate: (d) => _update(d.localPosition),
            onDoubleTap: widget.enabled ? () => widget.onChanged(0) : null,
            child: SizedBox(
              height: 22,
              child: CustomPaint(
                painter: _BalanceSliderPainter(
                  v,
                  palette: Skin.palette,
                  style: Skin.style,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BalanceSliderPainter extends CustomPainter {
  final double value;
  final SkinPalette palette;
  final SkinStyle style;

  _BalanceSliderPainter(
    this.value, {
    required this.palette,
    required this.style,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final w = size.width;
    const knobW = 12.0;
    const knobH = 16.0;
    final classic = style.isClassic;
    final modern = style.isModern;

    final groove = Rect.fromLTWH(0, cy - 3, w, 6);
    if (classic) {
      paintHardSurface(
        canvas,
        groove,
        color: palette.volumeGroove,
        border: palette.volumeGrooveBorder,
        highlight: palette.sliderHighlight,
        shadow: palette.windowEdge,
        inset: true,
      );
    } else {
      final gr = RRect.fromRectAndRadius(
        groove,
        Radius.circular(modern ? 4 : 2),
      );
      canvas.drawRRect(gr, Paint()..color = palette.volumeGroove);
      canvas.drawRRect(
        gr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = palette.volumeGrooveBorder,
      );
    }

    // Center detent tick.
    final centerX = w / 2;
    canvas.drawLine(
      Offset(centerX, cy - 3.5),
      Offset(centerX, cy + 3.5),
      Paint()
        ..color = palette.volumeGrooveBorder
        ..strokeWidth = 1,
    );

    final kx = (value + 1) * 0.5 * (w - knobW);
    final knobCenter = kx + knobW / 2;

    // Fill from center toward the thumb.
    final fillLeft = knobCenter < centerX ? knobCenter : centerX;
    final fillRight = knobCenter < centerX ? centerX : knobCenter;
    if (fillRight - fillLeft > 1) {
      final fr = RRect.fromRectAndRadius(
        Rect.fromLTRB(fillLeft, cy - 2, fillRight, cy + 2),
        Radius.circular(classic ? 0 : (modern ? 2 : 1.5)),
      );
      canvas.drawRRect(
        fr,
        Paint()
          ..shader = LinearGradient(colors: [palette.greenDim, palette.green])
              .createShader(Rect.fromLTWH(0, cy - 2, w, 4)),
      );
    }

    final knobRect = Rect.fromLTWH(kx, cy - knobH / 2, knobW, knobH);
    if (classic) {
      paintHardSurface(
        canvas,
        knobRect,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: palette.knobGradient,
          stops: const [0.0, 0.5, 1.0],
        ),
        border: palette.knobBorder,
        borderTopLeft: palette.goldBright,
        borderBottomRight: palette.knobBorder,
        highlight: palette.knobGripHighlight,
        shadow: palette.knobGrip,
        dropShadow: true,
      );
      final dark = Paint()
        ..color = palette.knobGrip
        ..strokeWidth = 1.2;
      final light = Paint()
        ..color = palette.knobGripHighlight
        ..strokeWidth = 1;
      for (final dx in const [3.5, 6.0, 8.5]) {
        canvas.drawLine(Offset(kx + dx, cy - 4), Offset(kx + dx, cy + 4), dark);
        canvas.drawLine(
          Offset(kx + dx + 1, cy - 4),
          Offset(kx + dx + 1, cy + 4),
          light,
        );
      }
    } else {
      final kr = RRect.fromRectAndRadius(
        knobRect,
        Radius.circular(modern ? 5 : 2),
      );
      canvas.drawRRect(
        kr.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color(0x77000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
      canvas.drawRRect(
        kr,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: palette.knobGradient,
            stops: const [0.0, 0.5, 1.0],
          ).createShader(knobRect),
      );
      canvas.drawRRect(
        kr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = palette.knobBorder,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BalanceSliderPainter old) =>
      old.value != value || old.palette != palette || old.style != style;
}

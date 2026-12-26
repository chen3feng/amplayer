import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Whether text of [textWidth] overflows [viewportWidth] and should scroll.
///
/// A small [tolerance] avoids scrolling because of sub-pixel rounding.
bool marqueeShouldScroll(
  double textWidth,
  double viewportWidth, {
  double tolerance = 0.5,
}) {
  return viewportWidth > 0 && textWidth > viewportWidth + tolerance;
}

/// Measures a single-line [text] laid out with [style].
Size measureMarqueeText(
  String text,
  TextStyle style, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();
  final size = Size(painter.width, painter.height);
  painter.dispose();
  return size;
}

/// Horizontal offset for a marquee at animation [progress] (`0..1`).
///
/// The text holds still for [startDelay], scrolls left by `textWidth + gap`
/// over [scrollDuration], then rests at the end for [endPause] before the
/// cycle repeats.
double marqueeOffset({
  required double textWidth,
  required double gap,
  required Duration startDelay,
  required Duration scrollDuration,
  required Duration endPause,
  required double progress,
}) {
  final distance = textWidth + gap;
  if (distance <= 0) return 0;
  final start = startDelay.inMicroseconds;
  final scroll = scrollDuration.inMicroseconds;
  final total = start + scroll + endPause.inMicroseconds;
  if (total <= 0 || scroll <= 0) return 0;
  final t = progress.clamp(0.0, 1.0) * total;
  if (t <= start) return 0;
  final scrollEnd = start + scroll;
  if (t >= scrollEnd) return -distance;
  return -distance * ((t - start) / scroll);
}

/// Single-line text that scrolls smoothly when it is wider than its slot.
///
/// Short text renders as a normal ellipsized line without animation. Long
/// text pauses briefly, scrolls left at [pixelsPerSecond], rests, then loops.
/// When the system requests reduced motion the text stays static. Changing
/// [text] or [resetKey] restarts the scroll from the beginning.
class MarqueeText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Object? resetKey;
  final double gap;
  final double pixelsPerSecond;
  final Duration startDelay;
  final Duration endPause;

  const MarqueeText({
    super.key,
    required this.text,
    required this.style,
    this.resetKey,
    this.gap = 36,
    this.pixelsPerSecond = 48,
    this.startDelay = const Duration(milliseconds: 900),
    this.endPause = const Duration(milliseconds: 1200),
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final reduceMotion = media.disableAnimations || media.accessibleNavigation;
    final scaler = media.textScaler;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final measured = measureMarqueeText(text, style, textScaler: scaler);
        if (!maxWidth.isFinite) {
          return Text(
            text,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
        }
        final scrolls =
            !reduceMotion && marqueeShouldScroll(measured.width, maxWidth);
        if (!scrolls) {
          return SizedBox(
            width: maxWidth,
            height: measured.height,
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          );
        }
        return _ScrollingMarquee(
          key: ValueKey<Object?>(
            '${resetKey ?? ''}|$text|${maxWidth.toStringAsFixed(1)}',
          ),
          text: text,
          style: style,
          width: maxWidth,
          height: measured.height,
          textWidth: measured.width,
          gap: gap,
          pixelsPerSecond: pixelsPerSecond,
          startDelay: startDelay,
          endPause: endPause,
        );
      },
    );
  }
}

class _ScrollingMarquee extends StatefulWidget {
  final String text;
  final TextStyle style;
  final double width;
  final double height;
  final double textWidth;
  final double gap;
  final double pixelsPerSecond;
  final Duration startDelay;
  final Duration endPause;

  const _ScrollingMarquee({
    super.key,
    required this.text,
    required this.style,
    required this.width,
    required this.height,
    required this.textWidth,
    required this.gap,
    required this.pixelsPerSecond,
    required this.startDelay,
    required this.endPause,
  });

  @override
  State<_ScrollingMarquee> createState() => _ScrollingMarqueeState();
}

class _ScrollingMarqueeState extends State<_ScrollingMarquee>
    with SingleTickerProviderStateMixin {
  late final Duration _scrollDuration;
  late final Duration _totalDuration;
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    final distance = widget.textWidth + widget.gap;
    final micros = (distance / widget.pixelsPerSecond * 1e6).round();
    _scrollDuration = Duration(microseconds: math.max(micros, 1000000));
    _totalDuration = widget.startDelay + _scrollDuration + widget.endPause;
    _controller = AnimationController(vsync: this, duration: _totalDuration)
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final offset = marqueeOffset(
              textWidth: widget.textWidth,
              gap: widget.gap,
              startDelay: widget.startDelay,
              scrollDuration: _scrollDuration,
              endPause: widget.endPause,
              progress: _controller.value,
            );
            return Transform.translate(offset: Offset(offset, 0), child: child);
          },
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            minWidth: 0,
            maxWidth: double.infinity,
            child: Text(
              widget.text,
              maxLines: 1,
              softWrap: false,
              style: widget.style,
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

/// Position updates arrive every 200 ms; animating each step linearly over
/// slightly more than that makes the fill glide instead of jumping.
const _kGlide = Duration(milliseconds: 260);

/// Thin progress line of the mini-player (gold fill, light track).
class QuranSmoothProgressLine extends StatelessWidget {
  const QuranSmoothProgressLine({super.key, required this.value, this.height = 4});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: _kGlide,
        curve: Curves.linear,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: height,
          backgroundColor: UIColorsToken.white.withValues(alpha: 0.85),
          valueColor: const AlwaysStoppedAnimation(UIColorsToken.yellow),
        ),
      ),
    );
  }
}

/// Gold ring around the full-screen play button showing surah progress.
/// Starts at the top and fills in the reading direction.
class QuranProgressRing extends StatelessWidget {
  const QuranProgressRing({super.key, required this.value, required this.child, this.strokeWidth = 4});

  final double value;
  final Widget child;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0.0, 1.0)),
      duration: _kGlide,
      curve: Curves.linear,
      builder: (context, v, child) => CustomPaint(
        foregroundPainter: _RingPainter(value: v, strokeWidth: strokeWidth, rtl: rtl),
        child: child,
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.strokeWidth, required this.rtl});

  final double value;
  final double strokeWidth;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(strokeWidth / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = UIColorsToken.white.withValues(alpha: 0.15);
    canvas.drawOval(arcRect, track);
    if (value <= 0) return;
    final fill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = UIColorsToken.yellow;
    const start = -math.pi / 2;
    final sweep = 2 * math.pi * value * (rtl ? -1 : 1);
    canvas.drawArc(arcRect, start, sweep, false, fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.strokeWidth != strokeWidth || old.rtl != rtl;
}

/// Surah progress bar of the full-screen player. Glides with the audio and
/// can be dragged: the bar previews the target ayah, the player jumps to it
/// on release.
class QuranPlayerSeekBar extends StatefulWidget {
  const QuranPlayerSeekBar({
    super.key,
    required this.progress,
    required this.ayahNumber,
    required this.versesCount,
    required this.onSeekToAyah,
  });

  /// 0..1 through the surah.
  final double progress;

  /// Current ayah (0 = basmala).
  final int ayahNumber;
  final int versesCount;
  final ValueChanged<int> onSeekToAyah;

  @override
  State<QuranPlayerSeekBar> createState() => _QuranPlayerSeekBarState();
}

class _QuranPlayerSeekBarState extends State<QuranPlayerSeekBar> {
  double? _drag;

  int _ayahAt(double fraction) => (fraction * widget.versesCount).ceil().clamp(1, widget.versesCount);

  void _update(Offset local, double width) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    var f = (local.dx / width).clamp(0.0, 1.0);
    if (rtl) f = 1 - f;
    setState(() => _drag = f);
  }

  void _end() {
    final f = _drag;
    setState(() => _drag = null);
    if (f != null) widget.onSeekToAyah(_ayahAt(f));
  }

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    final l10n = AppLocale.of(context);
    final dragging = _drag != null;
    final shownAyah = dragging ? _ayahAt(_drag!) : widget.ayahNumber;

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, c) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => _update(d.localPosition, c.maxWidth),
            onHorizontalDragUpdate: (d) => _update(d.localPosition, c.maxWidth),
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: () => setState(() => _drag = null),
            onTapUp: (d) {
              _update(d.localPosition, c.maxWidth);
              _end();
            },
            child: SizedBox(
              height: 28,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: (_drag ?? widget.progress).clamp(0.0, 1.0)),
                // Follow the finger instantly, glide with the audio.
                duration: dragging ? Duration.zero : _kGlide,
                curve: Curves.linear,
                builder: (context, v, _) => CustomPaint(
                  painter: _SeekBarPainter(
                    value: v,
                    rtl: Directionality.of(context) == TextDirection.rtl,
                    thumbRadius: dragging ? 9 : 6,
                  ),
                ),
              ),
            ),
          ),
        ),
        const UISpace.vert(4),
        Row(
          children: [
            Text(
              shownAyah == 0 ? l10n.quran_player_basmala : l10n.quran_player_ayah_of(shownAyah, widget.versesCount),
              style: typo.inter.bodySmall.copyWith(
                color: dragging ? UIColorsToken.textYellow : UIColorsToken.textParagraph,
              ),
            ),
            const Spacer(),
            Text(
              '${(widget.progress * 100).round()}%',
              style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph),
            ),
          ],
        ),
      ],
    );
  }
}

class _SeekBarPainter extends CustomPainter {
  _SeekBarPainter({required this.value, required this.rtl, required this.thumbRadius});

  final double value;
  final bool rtl;
  final double thumbRadius;

  @override
  void paint(Canvas canvas, Size size) {
    const trackHeight = 4.0;
    final y = size.height / 2;
    final track = RRect.fromLTRBR(0, y - trackHeight / 2, size.width, y + trackHeight / 2, const Radius.circular(4));
    canvas.drawRRect(track, Paint()..color = UIColorsToken.white.withValues(alpha: 0.2));

    final filled = size.width * value;
    final left = rtl ? size.width - filled : 0.0;
    final right = rtl ? size.width : filled;
    canvas.drawRRect(
      RRect.fromLTRBR(left, y - trackHeight / 2, right, y + trackHeight / 2, const Radius.circular(4)),
      Paint()..color = UIColorsToken.yellow,
    );

    final thumbX = rtl ? size.width - filled : filled;
    canvas.drawCircle(Offset(thumbX, y), thumbRadius, Paint()..color = UIColorsToken.textYellow);
  }

  @override
  bool shouldRepaint(_SeekBarPainter old) => old.value != value || old.rtl != rtl || old.thumbRadius != thumbRadius;
}

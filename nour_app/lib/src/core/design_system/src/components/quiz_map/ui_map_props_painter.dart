import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'ui_map_scene.dart';

/// Paints a run of scene props. When [clock] is given the painter repaints on
/// every tick and applies each prop's [UIMapMotion]; [clock] goes 0 → 1 and
/// repeats (one cycle = [UIMapClock.period]).
class UIMapPropsPainter extends CustomPainter {
  UIMapPropsPainter({
    required this.props,
    required this.scale,
    this.clock,
  }) : super(repaint: clock);

  final List<UIMapProp> props;
  final double scale;
  final Animation<double>? clock;

  static const _tau = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock?.value ?? 0;
    canvas.save();
    canvas.scale(scale);
    for (final p in props) {
      final art = p.art;
      if (art == null) continue;
      final rect = p.rectFor(art);
      final phase = (p.seed * 0.137) % 1;
      double wave(int speed) => math.sin(_tau * (speed * t + phase));

      var opacity = p.opacity;
      canvas.save();
      switch (clock == null ? UIMapMotion.none : p.motion) {
        case UIMapMotion.none:
        case UIMapMotion.flow:
          break;
        case UIMapMotion.sway:
          final pivot = rect.bottomCenter;
          canvas.translate(pivot.dx, pivot.dy);
          canvas.rotate(wave(2) * 0.035);
          canvas.translate(-pivot.dx, -pivot.dy);
        case UIMapMotion.bob:
          final c = rect.center;
          canvas.translate(0, wave(2) * 3);
          canvas.translate(c.dx, c.dy);
          canvas.rotate(wave(1) * 0.025);
          canvas.translate(-c.dx, -c.dy);
        case UIMapMotion.drift:
          canvas.translate(wave(1) * 6, 0);
        case UIMapMotion.twinkle:
          final k = (wave(3) + 1) / 2;
          opacity *= 0.3 + 0.7 * k;
          _scaleAround(canvas, rect.center, 0.8 + 0.25 * k);
        case UIMapMotion.pulse:
          final k = (wave(1) + 1) / 2;
          opacity *= 0.85 + 0.15 * k;
          _scaleAround(canvas, rect.center, 0.97 + 0.06 * k);
      }

      final flow = clock != null && p.motion == UIMapMotion.flow;
      final layered = opacity < 1 || flow;
      if (layered) {
        canvas.saveLayer(
          rect.inflate(8),
          Paint()..color = Color.fromRGBO(0, 0, 0, opacity.clamp(0, 1).toDouble()),
        );
      }
      art.paintInto(canvas, rect, flipX: p.flipX);
      if (flow) _paintFlow(canvas, rect, t, phase);
      if (layered) canvas.restore();
      canvas.restore();
    }
    canvas.restore();
  }

  /// Light bands running down the art, kept inside it (srcATop).
  void _paintFlow(Canvas canvas, Rect rect, double t, double phase) {
    final band = rect.height * 0.35;
    for (var i = 0; i < 2; i++) {
      final k = ((t * 2 + phase + i * 0.5) % 1);
      final top = rect.top - band + (rect.height + band) * k;
      final r = Rect.fromLTWH(rect.left, top, rect.width, band);
      canvas.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0x00FFFFFF),
              const Color(0x55FFFFFF),
              const Color(0x00FFFFFF),
            ],
          ).createShader(r),
      );
    }
  }

  static void _scaleAround(Canvas canvas, Offset c, double s) {
    canvas.translate(c.dx, c.dy);
    canvas.scale(s);
    canvas.translate(-c.dx, -c.dy);
  }

  @override
  bool shouldRepaint(UIMapPropsPainter old) =>
      old.props != props || old.scale != scale || old.clock != clock;
}

/// Shared clock of a map: one controller drives every animated prop and the
/// clouds, so the map costs one ticker whatever its size.
abstract final class UIMapClock {
  static const Duration period = Duration(seconds: 8);
}

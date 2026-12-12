import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animated "universe" icon: a planet with a tilted orbit, a moon travelling
/// on it and twinkling stars. Used by the Play button of the nav bar.
class UIUniverseIcon extends StatefulWidget {
  const UIUniverseIcon({
    super.key,
    this.size = 24,
    this.color = const Color(0xFFF6DD9B),
    this.animate = true,
  });

  final double size;
  final Color color;
  final bool animate;

  @override
  State<UIUniverseIcon> createState() => _UIUniverseIconState();
}

class _UIUniverseIconState extends State<UIUniverseIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void didUpdateWidget(UIUniverseIcon old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) _c.repeat();
    if (!widget.animate && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _UniversePainter(_c, widget.color),
      ),
    );
  }
}

class _UniversePainter extends CustomPainter {
  _UniversePainter(this.t, this.color) : super(repaint: t);

  final Animation<double> t;
  final Color color;

  static const _tau = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.save();
    canvas.scale(s);
    const c = Offset(12, 12.5);
    final v = t.value;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = color;

    // Orbit: tilted ellipse, the back half drawn before the planet.
    final orbit = Rect.fromCenter(center: Offset.zero, width: 21, height: 7.5);
    const tilt = -0.42;
    void inOrbit(void Function() draw) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(tilt);
      draw();
      canvas.restore();
    }

    final angle = _tau * v;
    final moon = Offset(math.cos(angle) * orbit.width / 2, math.sin(angle) * orbit.height / 2);
    final moonBehind = math.sin(angle) < 0;

    inOrbit(() {
      canvas.drawArc(orbit, math.pi, math.pi, false, stroke..color = color.withValues(alpha: 0.55));
      if (moonBehind) canvas.drawCircle(moon, 1.7, fill..color = color.withValues(alpha: 0.6));
    });

    // Planet.
    canvas.drawCircle(c, 5.6, Paint()..color = color);
    canvas.drawCircle(
      c + const Offset(1.6, 1.6),
      4.2,
      Paint()..color = const Color(0xFF2B3326).withValues(alpha: 0.28),
    );

    inOrbit(() {
      canvas.drawArc(orbit, 0, math.pi, false, stroke..color = color);
      if (!moonBehind) canvas.drawCircle(moon, 1.9, fill..color = color);
    });

    // Twinkling stars.
    for (final (pos, phase, r) in const [
      (Offset(3.5, 4), 0.0, 1.3),
      (Offset(20.5, 3.5), 0.33, 1.1),
      (Offset(19.5, 21), 0.66, 0.9),
    ]) {
      final k = (math.sin(_tau * (v * 2 + phase)) + 1) / 2;
      _sparkle(canvas, pos, r * (0.6 + 0.6 * k), Paint()..color = color.withValues(alpha: 0.35 + 0.65 * k));
    }
    canvas.restore();
  }

  void _sparkle(Canvas canvas, Offset c, double r, Paint p) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r * 2)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 2, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r * 2)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 2, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r * 2)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_UniversePainter old) => old.t != t || old.color != color;
}

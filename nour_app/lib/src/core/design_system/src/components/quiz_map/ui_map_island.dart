import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'ui_map_arts.dart';

/// A floating island built from map arts: the face of a universe in the
/// universes list. [arts] are keywords of [UIMapArts] (unknown ones are
/// skipped), placed back to front on the island.
class UIMapIsland extends StatefulWidget {
  const UIMapIsland({
    super.key,
    required this.arts,
    this.width = 260,
    this.ground = const Color(0xFF87936B),
    this.animate = true,
  });

  final List<String> arts;
  final double width;
  final Color ground;
  final bool animate;

  @override
  State<UIMapIsland> createState() => _UIMapIslandState();
}

class _UIMapIslandState extends State<UIMapIsland> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 5));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width;
    return SizedBox(
      width: w,
      height: w * 0.95,
      child: RepaintBoundary(
        child: CustomPaint(painter: _IslandPainter(_c, widget.arts, widget.ground)),
      ),
    );
  }
}

class _IslandPainter extends CustomPainter {
  _IslandPainter(this.t, this.arts, this.ground) : super(repaint: t);

  final Animation<double> t;
  final List<String> arts;
  final Color ground;

  /// Art slots on the island top, as (x centre, base y, width) fractions of
  /// the island width, back to front.
  static const _slots = [
    (0.36, 0.36, 0.46),
    (0.70, 0.38, 0.34),
    (0.22, 0.44, 0.22),
    (0.55, 0.47, 0.30),
    (0.80, 0.46, 0.18),
    (0.40, 0.50, 0.16),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final phase = math.sin(t.value * math.pi * 2);
    canvas.translate(0, phase * w * 0.015);

    final topRect = Rect.fromCenter(center: Offset(w / 2, w * 0.46), width: w * 0.92, height: w * 0.3);

    // Soft glow under the island.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w / 2, w * 0.88 - phase * w * 0.015), width: w * 0.5, height: w * 0.06),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // Rocky underside.
    final under = Path()
      ..moveTo(topRect.left, topRect.center.dy)
      ..cubicTo(w * 0.1, w * 0.62, w * 0.3, w * 0.7, w * 0.42, w * 0.84)
      ..quadraticBezierTo(w * 0.5, w * 0.9, w * 0.56, w * 0.82)
      ..cubicTo(w * 0.7, w * 0.68, w * 0.9, w * 0.6, topRect.right, topRect.center.dy)
      ..close();
    canvas.drawPath(
      under,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF7A6A4A), Color(0xFF4A3F2B), Color(0xFF2B2418)],
        ).createShader(Rect.fromLTWH(0, topRect.center.dy, w, w * 0.45)),
    );
    // Strata lines.
    final strata = Paint()
      ..color = const Color(0x33000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.006;
    for (var i = 1; i <= 3; i++) {
      final y = topRect.center.dy + i * w * 0.06;
      canvas.drawArc(
        Rect.fromCenter(center: Offset(w / 2, y - w * 0.05), width: w * (0.86 - i * 0.16), height: w * 0.12),
        0.2,
        math.pi - 0.4,
        false,
        strata,
      );
    }

    // Grass top with a darker rim.
    canvas.drawOval(topRect.shift(Offset(0, w * 0.018)), Paint()..color = Color.lerp(ground, const Color(0xFF000000), 0.3)!);
    canvas.drawOval(topRect, Paint()..color = ground);
    canvas.drawOval(
      Rect.fromCenter(center: topRect.center.translate(-w * 0.12, -w * 0.02), width: w * 0.4, height: w * 0.1),
      Paint()..color = const Color(0x22FFFFFF),
    );

    // Arts.
    var slot = 0;
    for (final key in arts) {
      final art = UIMapArts.byKey[key];
      if (art == null || slot >= _slots.length) continue;
      final (cx, by, fw) = _slots[slot++];
      final aw = w * fw;
      final ah = aw / art.aspectRatio;
      art.paintInto(canvas, Rect.fromLTWH(w * cx - aw / 2, w * by - ah, aw, ah));
    }
  }

  @override
  bool shouldRepaint(_IslandPainter old) => old.t != t || old.arts != arts || old.ground != ground;
}

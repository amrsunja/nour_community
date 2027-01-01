import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'ui_map_art.dart';
import 'ui_map_arts.dart';

/// A floating island built from map arts: the face of a universe in the
/// universes list. [arts] are keywords of [UIMapArts] (unknown ones are
/// skipped), placed back to front on the island. Water arts (the ark on the
/// flood, the parted sea…) go to a lagoon on the island's front rim instead,
/// spilling over its edge.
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

  /// Arts that sit on water: drawn in [_shoreSlots], front left then front
  /// right, after every other art.
  static const _shoreArts = {'ark_on_water', 'sea_parted'};

  /// Lagoons on the front rim, as (x centre, base y, art width, bob phase)
  /// fractions of the island width.
  static const _shoreSlots = [
    (0.21, 0.575, 0.25, 0.0),
    (0.765, 0.575, 0.25, 0.5),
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
    final shore = <UIMapArt>[];
    for (final key in arts) {
      final art = UIMapArts.byKey[key];
      if (art == null) continue;
      if (_shoreArts.contains(key)) {
        if (shore.length < _shoreSlots.length) shore.add(art);
        continue;
      }
      if (slot >= _slots.length) continue;
      final (cx, by, fw) = _slots[slot++];
      final aw = w * fw;
      final ah = aw / art.aspectRatio;
      art.paintInto(canvas, Rect.fromLTWH(w * cx - aw / 2, w * by - ah, aw, ah));
    }

    for (var i = 0; i < shore.length; i++) {
      _paintShore(canvas, w, topRect, shore[i], _shoreSlots[i]);
    }
  }

  /// A lagoon cut into the front rim, its water falling off the edge, and
  /// [art] bobbing on it.
  void _paintShore(Canvas canvas, double w, Rect top, UIMapArt art, (double, double, double, double) slot) {
    final (cx, by, fw, ph) = slot;
    final c = Offset(w * cx, w * by);
    final lagoon = Rect.fromCenter(center: c.translate(0, -w * 0.018), width: w * fw * 1.04, height: w * 0.07);

    // Stream falling off the rim, down the rocky underside.
    final fall = Path()
      ..moveTo(c.dx - w * 0.05, c.dy - w * 0.01)
      ..quadraticBezierTo(c.dx - w * 0.035, c.dy + w * 0.06, c.dx - w * 0.012, c.dy + w * 0.15)
      ..lineTo(c.dx + w * 0.012, c.dy + w * 0.15)
      ..quadraticBezierTo(c.dx + w * 0.035, c.dy + w * 0.06, c.dx + w * 0.05, c.dy - w * 0.01)
      ..close();
    canvas.drawPath(
      fall,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF4FB3C0), Color(0x993AA6B5), Color(0x003AA6B5)],
        ).createShader(Rect.fromLTWH(c.dx - w * 0.05, c.dy, w * 0.1, w * 0.15)),
    );
    // The lagoon is cut into the grass top and its rim.
    final island = Path()
      ..addOval(top)
      ..addOval(top.shift(Offset(0, w * 0.018)));
    canvas.save();
    canvas.clipPath(island);
    canvas.drawOval(lagoon.shift(Offset(0, w * 0.012)), Paint()..color = const Color(0xFF2F8F9C));
    canvas.drawOval(lagoon, Paint()..color = const Color(0xFF3AA6B5));
    canvas.restore();

    // The art's own water melts into the lagoon: below the lagoon's middle,
    // it is clipped to it.
    final bob = math.sin((t.value + ph) * math.pi * 4) * w * 0.004;
    final aw = w * fw;
    final ah = aw / art.aspectRatio;
    canvas.save();
    canvas.clipPath(
      Path.combine(
        PathOperation.union,
        Path()..addRect(Rect.fromLTRB(0, -w, w, lagoon.center.dy)),
        Path.combine(PathOperation.intersect, Path()..addOval(lagoon), island),
      ),
    );
    art.paintInto(canvas, Rect.fromLTWH(c.dx - aw / 2, c.dy - ah + bob, aw, ah));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IslandPainter old) => old.t != t || old.arts != arts || old.ground != ground;
}

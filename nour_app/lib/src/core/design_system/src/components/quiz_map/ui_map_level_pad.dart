import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../ui_tap.dart';

enum UIMapPadState {
  /// Passed: gold, with its best stars above.
  completed,

  /// The next level to play: gold, pulsing halo.
  current,

  /// Unlocked but not the frontier (replays): gold.
  available,

  /// Not unlocked yet: grey.
  locked,

  /// Needs Premium: grey with a lock.
  premium,
}

/// A level of the map: the gold 3D badge with a white star that stands on
/// the road (53×36 design units in Figma).
class UIMapLevelPad extends StatelessWidget {
  const UIMapLevelPad({
    super.key,
    required this.state,
    required this.scale,
    this.stars = 0,
    this.selected = false,
    this.onTap,
  });

  final UIMapPadState state;
  final double scale;
  final int stars;
  final bool selected;
  final VoidCallback? onTap;

  /// Box of the widget in design units; the badge centre is at [badgeCenter].
  static const Size box = Size(90, 80);
  static const Offset badgeCenter = Offset(45, 50);

  @override
  Widget build(BuildContext context) {
    final grey = state == UIMapPadState.locked || state == UIMapPadState.premium;
    Widget badge = CustomPaint(
      size: box * scale,
      painter: _PadPainter(
        state: state,
        stars: stars,
        scale: scale,
        grey: grey,
      ),
    );

    if (state == UIMapPadState.current || selected) {
      badge = Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: (badgeCenter.dx - 38) * scale,
            top: (badgeCenter.dy - 26) * scale,
            width: 76 * scale,
            height: 52 * scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.rectangle,
                borderRadius: BorderRadius.all(Radius.elliptical(38 * scale, 26 * scale)),
                border: Border.all(color: const Color(0xFFF6DD9B), width: 2.5 * scale),
                boxShadow: [
                  BoxShadow(color: const Color(0x99F6DD9B), blurRadius: 14 * scale),
                ],
              ),
            )
                .animate(onPlay: (c) => c.repeat())
                .scaleXY(begin: 0.85, end: 1.25, duration: 1400.ms, curve: Curves.easeOut)
                .fadeOut(begin: 1, duration: 1400.ms, curve: Curves.easeIn),
          ),
          badge,
        ],
      );
    }

    return Semantics(
      button: onTap != null,
      child: UITap(
        onTap: onTap,
        child: SizedBox.fromSize(size: box * scale, child: badge),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter({
    required this.state,
    required this.stars,
    required this.scale,
    required this.grey,
  });

  final UIMapPadState state;
  final int stars;
  final double scale;
  final bool grey;

  static const _goldTop = Color(0xFFDDBC72);
  static const _gold = Color(0xFFB9964E);
  static const _rimLight = Color(0xFF8D7034);
  static const _rimDark = Color(0xFF553F13);
  static const _greyTop = Color(0xFFB7BCAF);
  static const _grey = Color(0xFF959B8C);
  static const _greyRim = Color(0xFF656B5D);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    final c = UIMapLevelPad.badgeCenter;
    const w = 53.0, faceH = 30.0, depth = 6.0;

    final face = Rect.fromCenter(center: c - const Offset(0, depth / 2), width: w, height: faceH);
    final rim = face.shift(const Offset(0, depth));

    // Rim (thickness of the 3D badge).
    canvas.drawOval(
      rim,
      Paint()
        ..shader = LinearGradient(
          colors: grey ? const [_greyRim, _greyRim] : const [_rimLight, _rimDark],
        ).createShader(rim),
    );
    canvas.drawRect(
      Rect.fromLTRB(face.left, face.center.dy, face.right, rim.center.dy),
      Paint()..color = grey ? _greyRim : _rimDark,
    );
    canvas.drawOval(
      face,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: grey ? const [_greyTop, _grey] : const [_goldTop, _gold],
        ).createShader(face),
    );
    // Gloss.
    canvas.drawOval(
      Rect.fromLTWH(face.left + 8, face.top + 3, w - 16, faceH * 0.38),
      Paint()..color = Colors.white.withValues(alpha: grey ? 0.12 : 0.22),
    );

    if (state == UIMapPadState.premium) {
      _lock(canvas, face.center);
    } else {
      final starPaint = Paint()..color = Colors.white.withValues(alpha: grey ? 0.55 : 1);
      canvas.drawPath(_star(face.center, 9.5, 4.2), starPaint);
    }

    if (state == UIMapPadState.completed) {
      for (var i = 0; i < 3; i++) {
        final x = c.dx + (i - 1) * 15.0;
        final y = face.top - (i == 1 ? 12.0 : 8.0);
        final p = _star(Offset(x, y), 6.5, 2.9);
        canvas.drawPath(p.shift(const Offset(0, 1.2)), Paint()..color = _rimDark);
        canvas.drawPath(p, Paint()..color = i < stars ? const Color(0xFFF6DD9B) : const Color(0xFF6E7660));
      }
    }
    canvas.restore();
  }

  void _lock(Canvas canvas, Offset c) {
    final white = Paint()..color = Colors.white.withValues(alpha: 0.9);
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c + const Offset(0, 2.5), width: 13, height: 10),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(body, white);
    canvas.drawArc(
      Rect.fromCenter(center: c - const Offset(0, 2.5), width: 9, height: 10),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = white.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  static Path _star(Offset c, double outer, double inner) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r * 0.86);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_PadPainter old) =>
      old.state != state || old.stars != stars || old.scale != scale || old.grey != grey;
}

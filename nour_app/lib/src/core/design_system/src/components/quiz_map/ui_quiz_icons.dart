import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Battery used for the Quiz History energy. [level] goes 0 → 1.
class UIBatteryIcon extends StatelessWidget {
  const UIBatteryIcon({
    super.key,
    this.level = 1,
    this.size = 18,
    this.color = const Color(0xFFE8C570),
  });

  final double level;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(size, size * 0.62),
    painter: _BatteryPainter(level.clamp(0, 1).toDouble(), color),
  );
}

class _BatteryPainter extends CustomPainter {
  const _BatteryPainter(this.level, this.color);

  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final stroke = h * 0.13;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(stroke / 2, stroke / 2, w * 0.88 - stroke, h - stroke),
      Radius.circular(h * 0.22),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.9, h * 0.3, w * 0.1, h * 0.4), Radius.circular(h * 0.08)),
      Paint()..color = color,
    );
    if (level > 0) {
      final inner = body.outerRect.deflate(stroke * 1.4);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(inner.left, inner.top, inner.width * level, inner.height),
          Radius.circular(h * 0.1),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_BatteryPainter old) => old.level != level || old.color != color;
}

/// Five-pointed star (level stars, results).
class UIStarIcon extends StatelessWidget {
  const UIStarIcon({
    super.key,
    this.size = 20,
    this.filled = true,
    this.color = const Color(0xFFF6DD9B),
    this.emptyColor = const Color(0x33FFFFFF),
  });

  final double size;
  final bool filled;
  final Color color;
  final Color emptyColor;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _StarPainter(filled ? color : emptyColor));
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2;
    final inner = outer * 0.45;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r + outer * 0.06);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.08
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.color != color;
}

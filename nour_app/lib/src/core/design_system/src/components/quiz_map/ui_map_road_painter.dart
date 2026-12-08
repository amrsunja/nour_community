import 'package:flutter/widgets.dart';

/// The sandy road of the map and the round plates the levels stand on.
/// Three layers like the Figma road: shadow, edge, surface.
class UIMapRoadPainter extends CustomPainter {
  const UIMapRoadPainter({
    required this.path,
    required this.pads,
    required this.scale,
  });

  /// Road centre line in design units (already smoothed and trimmed).
  final Path path;
  final List<Offset> pads;
  final double scale;

  static const double roadWidth = 28;
  static const Size padSize = Size(63, 42);
  static const Color surface = Color(0xFFF7E4BD);
  static const Color edge = Color(0xFFC6B088);
  static const Color shadow = Color(0xFF718157);

  static const Offset _edgeOffset = Offset(1.64, 4.37);
  static const Offset _shadowOffset = Offset(2.73, 7.1);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    Paint stroke(Color c) => Paint()
      ..isAntiAlias = true
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = roadWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Paint fill(Color c) => Paint()
      ..isAntiAlias = true
      ..color = c;

    for (final (color, offset) in [
      (shadow.withValues(alpha: 0.55), _shadowOffset),
      (edge, _edgeOffset),
      (surface, Offset.zero),
    ]) {
      canvas.drawPath(path.shift(offset), stroke(color));
      for (final p in pads) {
        canvas.drawOval(
          Rect.fromCenter(center: p + offset, width: padSize.width, height: padSize.height),
          fill(color),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(UIMapRoadPainter old) =>
      old.path != path || old.pads != pads || old.scale != scale;
}

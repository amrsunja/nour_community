import 'package:flutter/widgets.dart';

/// The sandy road of the map and the round plates the levels stand on.
/// Three layers like the Figma road: shadow, edge, surface.
class UIMapRoadPainter extends CustomPainter {
  const UIMapRoadPainter({
    required this.path,
    required this.pads,
    required this.scale,
    this.cutStart = false,
  });

  /// Road centre line in design units (already smoothed and trimmed).
  final Path path;
  final List<Offset> pads;
  final double scale;

  /// Cuts the start of the road square (perpendicular to the road) instead of
  /// rounding it: a road that begins inside the tile, e.g. in a gate.
  final bool cutStart;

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

    // Half-plane ahead of the start line: clipping to it squares the start
    // cap. Each layer shifts it with itself, so the edge shows as the road's
    // thickness under the cut, like along its sides.
    Path? keep;
    final start = cutStart ? path.computeMetrics().firstOrNull?.getTangentForOffset(0) : null;
    if (start != null) {
      const big = 4000.0;
      final p = start.position, v = start.vector, n = Offset(-v.dy, v.dx);
      keep = Path()
        ..moveTo((p + n * big).dx, (p + n * big).dy)
        ..lineTo((p + n * big + v * big).dx, (p + n * big + v * big).dy)
        ..lineTo((p - n * big + v * big).dx, (p - n * big + v * big).dy)
        ..lineTo((p - n * big).dx, (p - n * big).dy)
        ..close();
    }

    for (final (color, offset) in [
      (shadow.withValues(alpha: 0.55), _shadowOffset),
      (edge, _edgeOffset),
      (surface, Offset.zero),
    ]) {
      if (keep != null) {
        canvas.save();
        canvas.clipPath(keep.shift(offset));
      }
      canvas.drawPath(path.shift(offset), stroke(color));
      if (keep != null) canvas.restore();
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
      old.path != path || old.pads != pads || old.scale != scale || old.cutStart != cutStart;
}

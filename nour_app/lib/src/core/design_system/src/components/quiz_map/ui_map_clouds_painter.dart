import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Clouds hiding the part of the map the user can't see yet.
///
/// Everything above [line] (in pixels, measured from the tile top) is covered.
/// [line] moving up parts the clouds; moving down rolls them in.
class UIMapCloudsPainter extends CustomPainter {
  UIMapCloudsPainter({
    required this.line,
    required this.clock,
    required this.seed,
    required this.scale,
    this.top,
    this.bleed = 0,
  }) : super(repaint: Listenable.merge([line, clock]));

  /// Extra px painted above the tile top (see [UIMapTile.bleed]).
  final double bleed;

  /// Upper edge of the clouds in px from the tile top (null = tile top). Used
  /// on the sky cap so the clouds end in a puffy bank under the stars.
  final double? top;

  /// Lower edge of the clouds, px from the top of this tile (<= 0: none).
  final ValueListenable<double> line;
  final Animation<double> clock;
  /// Same for every tile of a map, so the clouds join where tiles meet.
  final int seed;
  final double scale;

  static const Color light = Color(0xFFF4F6F1);
  static const Color mid = Color(0xFFE7ECE4);
  static const Color dark = Color(0xFFAFBDB1);

  static const _tau = math.pi * 2;

  /// How far the rolling edge (puffs + shadow) hangs below [line], at scale 1.
  static const double _overhang = 50;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = line.value;
    // The edge puffs hang below the line. When the line sits just above this
    // tile's top, the tile above clips them at its bottom, so this tile paints
    // the part that hangs into it.
    if (edge <= -_overhang * scale) return;
    final t = clock.value;
    final rnd = math.Random(seed);
    final w = size.width;
    canvas.clipRect(Rect.fromLTRB(0, -bleed, w, size.height));
    final ceil = top ?? -200 * scale;
    if (edge <= ceil) return;

    final shadowPaint = Paint()..color = dark.withValues(alpha: 0.55);
    final midPaint = Paint()..color = mid;
    final lightPaint = Paint()..color = light;

    // Solid body.
    final bodyBottom = edge - 30 * scale;
    if (bodyBottom > ceil) {
      canvas.drawRect(Rect.fromLTRB(0, ceil, w, math.min(bodyBottom, size.height)), midPaint);
    }

    // Puffs inside the body give it a cumulus texture. Rows start at the line
    // and go up, so two tiles with the same [seed] draw the same puffs where
    // they meet. Rows below the tile still use their random numbers.
    final rowGap = 64 * scale;
    final reach = 80 * scale;
    for (var y = bodyBottom - rowGap * 0.6; y > ceil + rowGap * 0.3; y -= rowGap) {
      if (y + reach < -bleed) break;
      final visible = y - reach < size.height;
      final count = 5 + rnd.nextInt(2);
      for (var i = 0; i < count; i++) {
        final r = (34 + rnd.nextDouble() * 26) * scale;
        final phase = rnd.nextDouble();
        final jx = rnd.nextDouble();
        final jy = rnd.nextDouble();
        if (!visible) continue;
        final x = (i + jx * 0.6) * w / (count - 0.4) + math.sin(_tau * (t + phase)) * 5 * scale;
        final cy = y + (jy - 0.5) * 18 * scale;
        canvas.drawCircle(Offset(x, cy + 6 * scale), r, midPaint);
        canvas.drawCircle(Offset(x, cy), r * 0.86, lightPaint);
      }
    }

    // Rolling edge: big puffs along the line, with a soft shadow on the map.
    final step = 44 * scale;
    final edgeRnd = math.Random(seed * 31 + 7);
    final puffs = <(Offset, double)>[];
    final edgeVisible = edge - 100 * scale < size.height;
    for (var x = -step / 2; edgeVisible && x < w + step; x += step) {
      final r = (34 + edgeRnd.nextDouble() * 20) * scale;
      final phase = edgeRnd.nextDouble();
      final dx = x + math.sin(_tau * (t + phase)) * 6 * scale;
      final dy = edge - r * 0.55 + math.sin(_tau * (2 * t + phase)) * 3 * scale;
      puffs.add((Offset(dx, dy), r));
    }
    for (final (c, r) in puffs) {
      canvas.drawCircle(c + Offset(0, 10 * scale), r, shadowPaint);
    }
    for (final (c, r) in puffs) {
      canvas.drawCircle(c + Offset(0, 4 * scale), r, midPaint);
    }
    for (final (c, r) in puffs) {
      canvas.drawCircle(c - Offset(r * 0.08, r * 0.05), r * 0.9, lightPaint);
    }

    // Upper bank (sky cap only).
    if (top != null) {
      final topRnd = math.Random(seed * 17 + 3);
      for (var x = -step / 2; x < w + step; x += step * 0.9) {
        final r = (30 + topRnd.nextDouble() * 22) * scale;
        final phase = topRnd.nextDouble();
        final c = Offset(
          x + math.sin(_tau * (t + phase)) * 5 * scale,
          ceil + r * 0.35 + math.sin(_tau * (2 * t + phase)) * 2 * scale,
        );
        canvas.drawCircle(c, r, midPaint);
        canvas.drawCircle(c - Offset(r * 0.06, r * 0.12), r * 0.85, lightPaint);
      }
    }
  }

  @override
  bool shouldRepaint(UIMapCloudsPainter old) =>
      old.line != line || old.clock != clock || old.seed != seed || old.scale != scale || old.top != top || old.bleed != bleed;
}

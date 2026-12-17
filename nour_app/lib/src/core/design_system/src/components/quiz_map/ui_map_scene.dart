import 'dart:math' as math;
import 'dart:ui';

import 'ui_map_art.dart';
import 'ui_map_arts.dart';

/// How a map prop moves. Keyword `a` of a scene layer.
enum UIMapMotion {
  none,

  /// Gentle rotation around the base (trees, palms).
  sway,

  /// Floating up and down (boats).
  bob,

  /// A light band running down the art (water, waterfalls).
  flow,

  /// Fading and scaling (stars, sparkles).
  twinkle,

  /// Slow breathing scale (moon, glowing things).
  pulse,

  /// Small horizontal drift (ripples, clouds).
  drift;

  static UIMapMotion parse(Object? v) =>
      UIMapMotion.values.firstWhere((m) => m.name == v, orElse: () => UIMapMotion.none);
}

/// One element of a scene: an art keyword placed in the tile.
///
/// JSON: `{"k": "tree", "x": 24, "y": 470, "w": 97, "h": 105, "flip": true,
///         "o": 0.8, "a": "sway", "z": 1}`
/// Coordinates are design units (the tile is 393 units wide), top-left of the
/// art box, y going down from the tile top.
class UIMapProp {
  const UIMapProp({
    required this.key,
    required this.x,
    required this.y,
    required this.w,
    this.h,
    this.flipX = false,
    this.opacity = 1,
    this.motion = UIMapMotion.none,
    this.front = false,
    this.seed = 0,
  });

  factory UIMapProp.fromJson(Map<String, dynamic> json, int index) => UIMapProp(
        key: json['k'] as String? ?? '',
        x: _d(json['x']),
        y: _d(json['y']),
        w: _d(json['w'], 40),
        h: json['h'] == null ? null : _d(json['h']),
        flipX: json['flip'] == true,
        opacity: _d(json['o'], 1).clamp(0, 1).toDouble(),
        motion: UIMapMotion.parse(json['a']),
        front: (json['z'] as num?) == 1,
        seed: index,
      );

  final String key;
  final double x;
  final double y;
  final double w;
  final double? h;
  final bool flipX;
  final double opacity;
  final UIMapMotion motion;

  /// Drawn above the road (`"z": 1`), e.g. a gate the road goes through.
  final bool front;
  final int seed;

  /// The art for [key], or null when this app version doesn't know it
  /// (new keywords never break old apps: the prop is skipped).
  UIMapArt? get art => UIMapArts.byKey[key];

  Rect rectFor(UIMapArt art) => Rect.fromLTWH(x, y, w, h ?? w / art.aspectRatio);
}

/// A map tile: one chapter, or a universe cap (the night sky above the last
/// chapter). Parsed from the `map` jsonb of `qh_chapters` / `qh_universes`.
/// Format: docs/quiz_history/MAP_FORMAT.md.
class UIMapScene {
  UIMapScene({
    required this.height,
    required this.background,
    required this.layers,
    required this.path,
    required this.pads,
  });

  /// Every scene is designed for a 393 units wide screen and scaled to the
  /// device width.
  static const double designWidth = 393;
  static const Color defaultBackground = Color(0xFF87936B);

  factory UIMapScene.fromJson(Map<String, dynamic>? json, {Color? background}) {
    final j = json ?? const {};
    final layers = (j['layers'] as List? ?? const [])
        .whereType<Map>()
        .toList()
        .asMap()
        .entries
        .map((e) => UIMapProp.fromJson(Map<String, dynamic>.from(e.value), e.key))
        .toList();
    return UIMapScene(
      height: _d(j['h'], 1179).clamp(40, 20000).toDouble(),
      background: _color(j['bg']) ?? background ?? defaultBackground,
      layers: layers,
      path: _points(j['path']),
      pads: _points(j['pads']),
    );
  }

  final double height;
  final Color background;
  final List<UIMapProp> layers;

  /// Road centre line, in play order (first level first).
  final List<Offset> path;

  /// Explicit level positions (centres), in play order.
  final List<Offset> pads;

  late final Path smoothPath = _catmullRom(path);

  /// [count] level positions: the explicit pads first, the missing ones
  /// spread evenly along the road after the last explicit pad.
  List<Offset> padsFor(int count) => _padsCache[count] ??= _computePads(count);
  final Map<int, List<Offset>> _padsCache = {};

  List<Offset> _computePads(int count) {
    if (count <= pads.length) return pads.take(count).toList();
    final metrics = smoothPath.computeMetrics().toList();
    if (metrics.isEmpty) {
      // No road: stack the pads in the middle of the tile.
      return [
        ...pads,
        for (var i = pads.length; i < count; i++)
          Offset(designWidth / 2, height * (1 - (i + 1) / (count + 1))),
      ];
    }
    final m = metrics.first;
    final start = pads.isEmpty ? m.length * 0.06 : _distanceOf(m, pads.last);
    final end = m.length * 0.97;
    final missing = count - pads.length;
    final step = (end - start) / (missing + (pads.isEmpty ? 0 : 1));
    return [
      ...pads,
      for (var i = 0; i < missing; i++)
        m.getTangentForOffset(start + step * (i + (pads.isEmpty ? 0 : 1)))?.position ??
            Offset(designWidth / 2, height / 2),
    ];
  }

  /// This scene grown by [extra] units at the bottom, with its entrance moved
  /// down so its lowest point sits [margin] units above the new bottom.
  ///
  /// The entrance is the road before level 1 and every prop that starts below
  /// level 1 (e.g. the gate the road comes through). The road is stretched
  /// between level 1 and its start; the levels and every other prop stay put.
  /// Used for the first chapter, whose bottom is the bottom of the map.
  UIMapScene withLoweredEntrance({required double extra, required double margin, required int levelCount}) {
    final positions = padsFor(levelCount);
    final newHeight = height + math.max(0.0, extra);
    if (positions.isEmpty) {
      return UIMapScene(height: newHeight, background: background, layers: layers, path: path, pads: pads);
    }
    final first = positions.first.dy;
    bool below(UIMapProp p) => p.y > first && p.art != null;
    var entranceBottom = first;
    for (final p in path) {
      if (p.dy > entranceBottom) entranceBottom = p.dy;
    }
    final roadStart = entranceBottom;
    for (final p in layers.where(below)) {
      entranceBottom = math.max(entranceBottom, p.rectFor(p.art!).bottom);
    }
    final shift = math.max(0.0, newHeight - margin - entranceBottom);
    double roadShift(double y) => y <= first || roadStart <= first ? 0 : shift * ((y - first) / (roadStart - first)).clamp(0.0, 1.0);
    return UIMapScene(
      height: newHeight,
      background: background,
      layers: [
        for (final p in layers)
          below(p)
              ? UIMapProp(
                  key: p.key,
                  x: p.x,
                  y: p.y + shift,
                  w: p.w,
                  h: p.h,
                  flipX: p.flipX,
                  opacity: p.opacity,
                  motion: p.motion,
                  front: p.front,
                  seed: p.seed,
                )
              : p,
      ],
      path: [for (final p in path) Offset(p.dx, p.dy + roadShift(p.dy))],
      // Pin the levels: with fewer explicit pads than levels the rest are
      // spread along the road, which just changed.
      pads: positions,
    );
  }

  /// Distance along the road of the point closest to [p].
  double roadDistanceOf(Offset p) {
    final metrics = smoothPath.computeMetrics().toList();
    if (metrics.isEmpty) return 0;
    return _distanceOf(metrics.first, p);
  }

  static double _distanceOf(PathMetric m, Offset p) {
    var best = 0.0;
    var bestD = double.infinity;
    for (var d = 0.0; d <= m.length; d += 4) {
      final pos = m.getTangentForOffset(d)?.position;
      if (pos == null) continue;
      final dist = (pos - p).distanceSquared;
      if (dist < bestD) {
        bestD = dist;
        best = d;
      }
    }
    return best;
  }

  static Path _catmullRom(List<Offset> pts) {
    final path = Path();
    if (pts.length < 2) return path;
    path.moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[math.max(i - 1, 0)];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = pts[math.min(i + 2, pts.length - 1)];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path;
  }
}

/// Universe-wide scene parts: the cap drawn above the last chapter (`top`,
/// e.g. the night sky) and optionally below the first one (`bottom`).
class UIMapUniverseScene {
  const UIMapUniverseScene({this.top, this.bottom});

  factory UIMapUniverseScene.fromJson(Map<String, dynamic>? json) {
    final j = json ?? const {};
    UIMapScene? cap(String k) =>
        j[k] is Map ? UIMapScene.fromJson(Map<String, dynamic>.from(j[k] as Map)) : null;
    return UIMapUniverseScene(top: cap('top'), bottom: cap('bottom'));
  }

  final UIMapScene? top;
  final UIMapScene? bottom;
}

double _d(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;

List<Offset> _points(Object? v) => (v as List? ?? const [])
    .whereType<List>()
    .where((p) => p.length >= 2 && p[0] is num && p[1] is num)
    .map((p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()))
    .toList();

Color? _color(Object? v) {
  if (v is! String) return null;
  final hex = v.replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$').hasMatch(hex)) return null;
  final value = int.parse(hex.length == 6 ? 'FF$hex' : hex.substring(6) + hex.substring(0, 6), radix: 16);
  return Color(value);
}

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'ui_map_clouds_painter.dart';
import 'ui_map_level_pad.dart';
import 'ui_map_props_painter.dart';
import 'ui_map_road_painter.dart';
import 'ui_map_scene.dart';

/// Renders one [UIMapScene] (a chapter, or a universe cap) at [width].
///
/// Layers, bottom to top: background colour, props (`z` 0), road with the
/// level plates, props with `"z": 1`, level pads, clouds.
/// Props that don't move are cached in their own [RepaintBoundary]; only the
/// animated ones repaint with [clock].
class UIMapTile extends StatelessWidget {
  const UIMapTile({
    super.key,
    required this.scene,
    required this.width,
    required this.clock,
    this.pads = const [],
    this.trimRoad = false,
    this.cloudLine,
    this.cloudTop,
    this.seed = 0,
  });

  final UIMapScene scene;
  final double width;
  final Animation<double> clock;

  /// One widget per level, in play order, usually [UIMapLevelPad]s.
  final List<Widget> pads;

  /// Cut the road right after the last pad (last chapter of a universe).
  final bool trimRoad;

  /// Lower edge of the clouds in px from the top of this tile; null = none.
  final ValueListenable<double>? cloudLine;

  /// Upper edge of the clouds in px from the tile top (sky cap); null = top.
  final double? cloudTop;
  final int seed;

  /// Px the tile paints above its own top. Tile heights are fractional, so
  /// two tiles share a half-covered pixel row where they meet, and the page
  /// background showed through as a dark hairline. The tile above is painted
  /// after this one (list order) and covers the bleed, except that shared row,
  /// which now blends with map instead of the background.
  static const double bleed = 2;

  double get scale => width / UIMapScene.designWidth;
  double get height => scene.height * scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final positions = scene.padsFor(pads.length);
    final back = scene.layers.where((l) => !l.front).toList();
    final front = scene.layers.where((l) => l.front).toList();

    Path road = scene.smoothPath;
    if (trimRoad && positions.isNotEmpty) {
      final metrics = road.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final d = scene.roadDistanceOf(positions.last);
        road = metrics.first.extractPath(0, d);
      }
    }

    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        clipper: const _BleedClipper(bleed),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(left: 0, right: 0, top: -bleed, bottom: 0, child: ColoredBox(color: scene.background)),
            ..._propRuns(back, s),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: UIMapRoadPainter(
                    path: road,
                    pads: positions,
                    scale: s,
                    // A road starting inside the tile (not at its edge, where
                    // it joins the next chapter) starts with a square cut.
                    cutStart: scene.path.isNotEmpty && scene.path.first.dy < scene.height - 0.5 && scene.path.first.dy > 0.5,
                  ),
                ),
              ),
            ),
            ..._propRuns(front, s),
            for (var i = 0; i < pads.length; i++)
              Positioned(
                left: (positions[i].dx - UIMapLevelPad.badgeCenter.dx) * s,
                top: (positions[i].dy - UIMapLevelPad.badgeCenter.dy - 4) * s,
                width: UIMapLevelPad.box.width * s,
                height: UIMapLevelPad.box.height * s,
                child: pads[i],
              ),
            if (cloudLine != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: UIMapCloudsPainter(
                      line: cloudLine!,
                      clock: clock,
                      seed: seed,
                      scale: s,
                      top: cloudTop,
                      bleed: bleed,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Consecutive static / animated props, in z order. Static runs are
  /// rasterized once; animated runs repaint with the clock.
  List<Widget> _propRuns(List<UIMapProp> props, double s) {
    final runs = <Widget>[];
    var start = 0;
    bool animated(UIMapProp p) => p.motion != UIMapMotion.none;
    for (var i = 1; i <= props.length; i++) {
      if (i == props.length || animated(props[i]) != animated(props[start])) {
        final run = props.sublist(start, i);
        final moving = animated(run.first);
        runs.add(
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: UIMapPropsPainter(
                    props: run,
                    scale: s,
                    clock: moving ? clock : null,
                  ),
                ),
              ),
            ),
          ),
        );
        start = i;
      }
    }
    return runs;
  }
}

/// Pad centres of a scene for [count] levels, in px inside a tile of [width].
List<Offset> uiMapPadCenters(UIMapScene scene, int count, double width) {
  final s = width / UIMapScene.designWidth;
  return [for (final p in scene.padsFor(count)) p * s];
}

/// The tile's own rect, grown by [top] px upwards.
class _BleedClipper extends CustomClipper<Rect> {
  const _BleedClipper(this.top);

  final double top;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -top, size.width, size.height);

  @override
  bool shouldReclip(_BleedClipper old) => old.top != top;
}

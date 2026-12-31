import 'package:flutter/widgets.dart';

/// One filled (or stroked) path of a [UIMapArt], in the art's own coordinate
/// space (its SVG viewBox).
class UIMapShape {
  UIMapShape(
    this.color,
    this.path, {
    this.shader,
    this.strokeWidth,
    this.cap = StrokeCap.butt,
    this.join = StrokeJoin.miter,
  });

  /// ARGB colour (ignored when [shader] is set, except for its alpha).
  final int color;
  final Path path;
  final Shader? shader;

  /// Null = filled shape.
  final double? strokeWidth;
  final StrokeCap cap;
  final StrokeJoin join;

  late final Paint paint = Paint()
    ..isAntiAlias = true
    ..color = Color(color)
    ..shader = shader
    ..style = strokeWidth == null ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = strokeWidth ?? 0
    ..strokeCap = cap
    ..strokeJoin = join;
}

/// A vector illustration of the Quiz History map (tree, rock, village…),
/// drawn natively with [Canvas] paths. Instances are generated from SVGs by
/// `tool/quiz_map/gen_map_arts.py` into `ui_map_arts.dart`.
///
/// Shapes are built lazily the first time the art is painted, then cached.
class UIMapArt {
  UIMapArt({
    required this.key,
    required this.width,
    required this.height,
    required List<UIMapShape> Function() build,
  }) : _build = build;

  /// Keyword used by the map scenes (`layers[].k`).
  final String key;

  /// Natural size in design units (a phone is 393 units wide).
  final double width;
  final double height;

  final List<UIMapShape> Function() _build;
  late final List<UIMapShape> shapes = _build();

  double get aspectRatio => width / height;

  /// Paints the art into [rect] (stretched to it), mirrored when [flipX].
  void paintInto(Canvas canvas, Rect rect, {bool flipX = false}) {
    canvas.save();
    canvas.translate(rect.left, rect.top);
    if (flipX) {
      canvas.translate(rect.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.scale(rect.width / width, rect.height / height);
    for (final s in shapes) {
      canvas.drawPath(s.path, s.paint);
    }
    canvas.restore();
  }
}

class UIMapArtPainter extends CustomPainter {
  const UIMapArtPainter(this.art, {this.flipX = false});

  final UIMapArt art;
  final bool flipX;

  @override
  void paint(Canvas canvas, Size size) => art.paintInto(canvas, Offset.zero & size, flipX: flipX);

  @override
  bool shouldRepaint(UIMapArtPainter old) => old.art != art || old.flipX != flipX;
}

/// Base widget of every generated art widget (`UIMapTree`, `UIMapVillage`…).
/// Give a [width] (height follows the art's ratio), a [height], or both.
abstract class UIMapArtWidget extends StatelessWidget {
  const UIMapArtWidget({super.key, this.width, this.height, this.flipX = false});

  final double? width;
  final double? height;
  final bool flipX;

  UIMapArt get art;

  @override
  Widget build(BuildContext context) {
    final a = art;
    final w = width ?? (height != null ? height! * a.aspectRatio : a.width);
    final h = height ?? w / a.aspectRatio;
    return RepaintBoundary(
      child: CustomPaint(size: Size(w, h), painter: UIMapArtPainter(a, flipX: flipX)),
    );
  }
}

/// Generic art widget for an art picked at runtime (e.g. from a keyword).
class UIMapArtView extends UIMapArtWidget {
  const UIMapArtView(this._art, {super.key, super.width, super.height, super.flipX});

  final UIMapArt _art;

  @override
  UIMapArt get art => _art;
}

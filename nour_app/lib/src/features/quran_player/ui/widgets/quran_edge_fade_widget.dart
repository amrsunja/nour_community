import 'package:flutter/material.dart';

/// Fades [child] out towards its edges instead of cutting it off: the
/// horizontal start/end (ayah carousel) or the top/bottom (ayah text).
class QuranEdgeFadeWidget extends StatelessWidget {
  const QuranEdgeFadeWidget({super.key, required this.child, this.axis = Axis.vertical, this.fadeExtent = 28});

  final Widget child;
  final Axis axis;

  /// Length of each faded band, in logical pixels.
  final double fadeExtent;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final length = axis == Axis.vertical ? c.maxHeight : c.maxWidth;
        if (!length.isFinite || length <= 0) return child;
        final stop = (fadeExtent / length).clamp(0.0, 0.5);
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => LinearGradient(
            begin: axis == Axis.vertical ? Alignment.topCenter : Alignment.centerLeft,
            end: axis == Axis.vertical ? Alignment.bottomCenter : Alignment.centerRight,
            colors: const [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
            stops: [0, stop, 1 - stop, 1],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

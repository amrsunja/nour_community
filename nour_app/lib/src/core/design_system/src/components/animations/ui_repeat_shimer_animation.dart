import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Loops a light sweep across [child].
///
/// [sweepDuration] is how long one sweep takes and [pause] is the rest between
/// sweeps. A slower sweep with a longer pause reads as smoother and calmer.
class UiRepeatShimerAnimation extends HookWidget {
  const UiRepeatShimerAnimation({
    super.key,
    required this.child,
    this.sweepDuration = const Duration(seconds: 1),
    this.pause = const Duration(seconds: 3),
    this.color,
    this.curve = Curves.linear,
  });

  final Widget child;
  final Duration sweepDuration;
  final Duration pause;
  final Color? color;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController();

    return child.animate(
      controller: controller,
      onPlay: (c) => c.repeat()
    ).shimmer(
      duration: sweepDuration,
      delay: pause,
      color: color ?? UIColorsToken.white.withValues(alpha: 0.35),
      curve: curve,
    );
  }
}


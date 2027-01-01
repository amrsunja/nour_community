import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';

import '../state_management/premium_provider.dart';

/// Wraps a round avatar of [avatarSize] and, when the user has any Premium
/// (solo, family owner or member), circles it with a gold ring: a bright
/// highlight slowly runs around it over a soft, breathing golden glow.
/// The ring is drawn just outside the avatar, so the layout doesn't change.
/// Display only: access is always re-checked by the server.
class PremiumAvatarRing extends ConsumerWidget {
  const PremiumAvatarRing({super.key, required this.avatarSize, required this.child});

  final double avatarSize;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPremium = ref.watch(isPremiumProvider);
    if (!isPremium) return child;

    final ring = PremiumGoldRing.geometry(avatarSize);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned(
          left: -ring.overflow,
          top: -ring.overflow,
          right: -ring.overflow,
          bottom: -ring.overflow,
          child: IgnorePointer(
            child: PremiumGoldRing(
              avatarSize: avatarSize,
            ).animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.9, 0.9), end: const Offset(1, 1), duration: 500.ms, curve: Curves.easeOutBack),
          ),
        ),
        child,
      ],
    );
  }
}

/// The animated gold ring alone, sized to sit around an avatar of
/// [avatarSize] (its box is [PremiumGoldRingGeometry.overflow] px bigger on
/// every side). Stays still when the system asks for reduced motion.
class PremiumGoldRing extends HookWidget {
  const PremiumGoldRing({super.key, required this.avatarSize});

  final double avatarSize;

  /// One full turn of the highlight; the glow breathes twice per turn.
  static const Duration period = Duration(milliseconds: 4200);

  static PremiumGoldRingGeometry geometry(double avatarSize) {
    final stroke = (avatarSize * 0.05).clamp(2.0, 4.0);
    final gap = (avatarSize * 0.035).clamp(1.5, 4.0);
    final glow = (avatarSize * 0.14).clamp(5.0, 12.0);
    return PremiumGoldRingGeometry(stroke: stroke, gap: gap, glow: glow);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final controller = useAnimationController(duration: period);
    useEffect(() {
      if (still) {
        controller.value = 0.15;
      } else {
        controller.repeat();
      }
      return null;
    }, [still]);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _GoldRingPainter(t: controller, geometry: geometry(avatarSize)),
      ),
    );
  }
}

class PremiumGoldRingGeometry {
  const PremiumGoldRingGeometry({required this.stroke, required this.gap, required this.glow});

  /// Ring thickness.
  final double stroke;

  /// Space between the avatar edge and the ring.
  final double gap;

  /// Blur reach of the glow outside the ring.
  final double glow;

  /// How far the painted box reaches past the avatar on each side.
  double get overflow => gap + stroke + glow;
}

class _GoldRingPainter extends CustomPainter {
  _GoldRingPainter({required this.t, required this.geometry}) : super(repaint: t);

  final Animation<double> t;
  final PremiumGoldRingGeometry geometry;

  static const Color _deep = Color(0xFF9A7432);
  static const Color _light = Color(0xFFFFF1C9);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final g = geometry;
    final radius = size.shortestSide / 2 - g.glow - g.stroke / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final turn = t.value * 2 * math.pi;
    // 0..1, twice per turn.
    final breath = 0.5 + 0.5 * math.sin(turn * 2);

    // Soft glow behind the ring, breathing.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = g.stroke * 2.2
        ..color = UIColorsToken.textYellow.withValues(alpha: 0.28 + 0.32 * breath)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, g.glow * (0.45 + 0.2 * breath)),
    );

    // The ring: gold with a bright highlight running around it.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = g.stroke
        ..shader = SweepGradient(
          colors: const [_deep, UIColorsToken.yellow, UIColorsToken.textYellow, _light, UIColorsToken.textYellow, UIColorsToken.yellow, _deep],
          stops: const [0, 0.22, 0.4, 0.5, 0.6, 0.78, 1],
          transform: GradientRotation(turn),
        ).createShader(rect),
    );

    // A small spark riding on the highlight.
    final spark = center + Offset(math.cos(turn + math.pi), math.sin(turn + math.pi)) * radius;
    canvas.drawCircle(
      spark,
      g.stroke * 1.1,
      Paint()
        ..color = _light.withValues(alpha: 0.55 + 0.35 * breath)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, g.stroke * 0.9),
    );
  }

  @override
  bool shouldRepaint(_GoldRingPainter old) => old.t != t || old.geometry != geometry;
}

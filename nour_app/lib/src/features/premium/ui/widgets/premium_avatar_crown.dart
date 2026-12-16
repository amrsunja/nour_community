import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';

import '../state_management/premium_provider.dart';

/// Wraps an avatar of [avatarSize] and, when the user has any Premium
/// (solo, family owner or member), floats a small crown above its top-end
/// edge with a slow levitation and a soft golden glow. Display only: access is
/// always re-checked by the server.
class PremiumAvatarCrown extends ConsumerWidget {
  const PremiumAvatarCrown({super.key, required this.avatarSize, required this.child});

  final double avatarSize;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPremium = ref.watch(isPremiumProvider);
    if (!isPremium) return child;

    final crown = avatarSize * 0.34;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: -crown * 0.55,
          end: -crown * 0.1,
          child: IgnorePointer(child: PremiumLevitatingCrown(size: crown)),
        ),
      ],
    );
  }
}

/// The crown alone: tilted, floating up and down, with a breathing glow.
class PremiumLevitatingCrown extends StatelessWidget {
  const PremiumLevitatingCrown({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Transform.rotate(
      // Leans outward, like a crown set on the avatar's top corner.
      angle: (rtl ? -1 : 1) * 0.32,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            UICornerGlow(
              diameter: size * 0.85,
              blur: size * 0.3,
              color: UIColorsToken.yellow.withValues(alpha: 0.35),
            ).animate(onPlay: (c) => c.repeat(reverse: true)).fade(
              begin: 0.25,
              end: 0.6,
              duration: 1800.ms,
              curve: Curves.easeInOut,
            ),
            Assets.images.premiumCrown.image(
              width: size,
              height: size,
              filterQuality: FilterQuality.medium,
            ),
          ],
        ),
      ),
    )
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .moveY(begin: 0, end: -size * 0.14, duration: 1600.ms, curve: Curves.easeInOutSine)
        .animate()
        .scale(begin: const Offset(0.4, 0.4), end: const Offset(1, 1), duration: 450.ms, curve: Curves.easeOutBack)
        .fadeIn(duration: 300.ms);
  }
}

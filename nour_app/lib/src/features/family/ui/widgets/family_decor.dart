import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Glass card used across the Family hub: a translucent green-to-black
/// surface over the page gradient. [highlight] adds the gold "me" accent.
BoxDecoration familyCardDecoration({bool highlight = false, double radius = 16}) => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: highlight
        ? [UIColorsToken.yellow.withValues(alpha: 0.18), UIColorsToken.bgSecondaryGreen.withValues(alpha: 0.6)]
        : [UIColorsToken.bgTertiaryGreen.withValues(alpha: 0.5), UIColorsToken.bgSurface.withValues(alpha: 0.8)],
  ),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: highlight ? UIColorsToken.textYellow.withValues(alpha: 0.5) : UIColorsToken.white.withValues(alpha: 0.08)),
  boxShadow: highlight ? [BoxShadow(color: UIColorsToken.yellow.withValues(alpha: 0.14), blurRadius: 20, spreadRadius: -6)] : null,
);

/// Staggered entrance shared by the hub's blocks (same feel as the paywall).
Widget familyEnter(BuildContext context, Widget child, int step) {
  if (MediaQuery.of(context).disableAnimations) return child.animate().fadeIn(duration: 250.ms);
  return child
      .animate(delay: Duration(milliseconds: 120 + 90 * step))
      .fadeIn(duration: 450.ms, curve: Curves.easeOut)
      .moveY(begin: 18, end: 0, duration: 550.ms, curve: Curves.easeOutCubic);
}

class _StarSpec {
  const _StarSpec(this.x, this.y, this.size, this.delayMs, this.periodMs, this.drift);

  /// Horizontal position as a fraction of the width (0..1).
  final double x;

  /// Vertical position as a fraction of the height (0..1).
  final double y;
  final double size;
  final int delayMs;
  final int periodMs;

  /// Vertical float amplitude in px.
  final double drift;
}

/// Gold 3D stars (premium_star.png) that pop in, then float, sway and twinkle,
/// over a field of tiny sparkles. Purely decorative; ignores pointers.
/// With Reduce Motion the stars are static.
class FamilyFloatingStars extends StatelessWidget {
  const FamilyFloatingStars({super.key, this.dense = true});

  /// Fewer, smaller stars when false (compact sections).
  final bool dense;

  static const _all = [
    _StarSpec(0.06, 0.10, 26, 200, 3400, 7),
    _StarSpec(0.90, 0.05, 34, 450, 4000, 9),
    _StarSpec(0.22, 0.30, 12, 700, 2600, 4),
    _StarSpec(0.80, 0.32, 16, 900, 3000, 5),
    _StarSpec(0.03, 0.55, 14, 1100, 2800, 5),
    _StarSpec(0.96, 0.62, 20, 600, 3600, 6),
    _StarSpec(0.68, 0.14, 10, 1300, 2400, 3),
    _StarSpec(0.34, 0.06, 9, 1500, 2200, 3),
  ];

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final specs = dense ? _all : _all.take(4).toList();

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          final stars = [
            for (final s in specs)
              Positioned(
                left: s.x * box.maxWidth - s.size / 2,
                top: s.y * box.maxHeight,
                child: _FloatingStar(spec: s, reduceMotion: reduceMotion),
              ),
          ];
          final field = Stack(clipBehavior: Clip.none, children: stars);
          if (reduceMotion) return field;
          return UiRepeatingStarsAnimation(
            starCount: dense ? 22 : 12,
            maxSize: 3.2,
            seed: dense ? 11 : 5,
            color: UIColorsToken.textYellow,
            child: SizedBox(width: box.maxWidth, height: box.maxHeight, child: field),
          );
        },
      ),
    );
  }
}

class _FloatingStar extends StatelessWidget {
  const _FloatingStar({required this.spec, required this.reduceMotion});
  final _StarSpec spec;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final image = Assets.images.premiumStar.image(width: spec.size, filterQuality: FilterQuality.medium);
    if (reduceMotion) return Opacity(opacity: 0.7, child: image);

    final period = Duration(milliseconds: spec.periodMs);
    // Loop: float up/down, sway, and twinkle. Each star has its own period
    // so they never move in sync.
    final looping = image
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .moveY(begin: -spec.drift / 2, end: spec.drift / 2, duration: period, curve: Curves.easeInOut)
        .rotate(begin: -0.03, end: 0.03, duration: period, curve: Curves.easeInOut)
        .scaleXY(begin: 0.85, end: 1.05, duration: period * 0.5, curve: Curves.easeInOut)
        .fade(begin: 0.55, end: 1, duration: period * 0.5);

    // Entrance: pop in with a little spin.
    return looping
        .animate(delay: Duration(milliseconds: spec.delayMs))
        .fadeIn(duration: 400.ms)
        .scaleXY(begin: 0, end: 1, duration: 900.ms, curve: Curves.elasticOut)
        .rotate(begin: -0.25, end: 0, duration: 900.ms, curve: Curves.easeOutBack);
  }
}

/// Large hero star with a breathing gold glow and a shimmer sweep.
class FamilyHeroStar extends StatelessWidget {
  const FamilyHeroStar({super.key, this.size = 92});
  final double size;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final image = Assets.images.premiumStar.image(width: size, filterQuality: FilterQuality.medium);
    final glow = OverflowBox(
      maxWidth: size * 2.2,
      maxHeight: size * 2.2,
      child: Container(
        width: size * 2.2,
        height: size * 2.2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [UIColorsToken.yellow.withValues(alpha: 0.32), UIColorsToken.yellow.withValues(alpha: 0)]),
        ),
      ),
    );
    if (reduceMotion) {
      return SizedBox(
        width: size * 2.2,
        height: size * 1.5,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [glow, image]),
      );
    }
    return SizedBox(
      width: size * 2.2,
      height: size * 1.5,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          glow.animate(onPlay: (c) => c.repeat(reverse: true)).scaleXY(begin: 0.8, end: 1.1, duration: 2000.ms, curve: Curves.easeInOut),
          image
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .moveY(begin: -4, end: 4, duration: 2600.ms, curve: Curves.easeInOut)
              .rotate(begin: -0.02, end: 0.02, duration: 2600.ms, curve: Curves.easeInOut)
              .animate(onPlay: (c) => c.repeat())
              .shimmer(delay: 2200.ms, duration: 1400.ms, color: UIColorsToken.white.withValues(alpha: 0.45))
              .animate()
              .fadeIn(duration: 400.ms)
              .scaleXY(begin: 0.3, end: 1, duration: 1000.ms, curve: Curves.elasticOut),
        ],
      ),
    );
  }
}

/// Section title with a small gold star in front and an optional trailing
/// action.
class FamilySectionTitle extends StatelessWidget {
  const FamilySectionTitle({super.key, required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 14),
      child: Row(
        children: [
          Assets.images.premiumStar.image(width: 18, filterQuality: FilterQuality.medium),
          const UISpace.horz(8),
          Expanded(
            child: Text(title, style: typo.inter.title.copyWith(color: UIColorsToken.white)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

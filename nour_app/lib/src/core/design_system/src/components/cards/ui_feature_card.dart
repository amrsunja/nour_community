import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Compact feature / choice card: floating art on the leading side, title +
/// subtitle, optional badge (e.g. "+10"), chevron. Gradient surface with a
/// thin gold border, a golden light behind the art, optional twinkling stars,
/// and a soft shimmer sweeping across it from time to time.
///
/// Used by the quiz picker sheet and the dashboard Dua Wall teaser.
class UIFeatureCard extends StatelessWidget {
  const UIFeatureCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.art,
    required this.onTap,
    this.badge,
    this.starry = false,
    this.compact = false,
  });

  final String title;
  final String subtitle;
  final List<Color> colors;
  final Widget art;
  final VoidCallback onTap;
  final String? badge;
  final bool starry;

  /// Lower card (smaller art box and padding), for inline page sections.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Semantics(
      button: true,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: UITap(
        onTap: onTap,
        child: UiRepeatShimerAnimation(
          sweepDuration: const Duration(milliseconds: 1600),
          pause: const Duration(milliseconds: 2800),
          color: UIColorsToken.white.withValues(alpha: 0.10),
          curve: Curves.easeInOut,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart.resolve(Directionality.of(context)),
                end: AlignmentDirectional.bottomEnd.resolve(Directionality.of(context)),
                colors: colors,
              ),
              border: Border.all(color: UIColorsToken.yellow.withValues(alpha: 0.22)),
            ),
            child: Stack(
              children: [
                if (starry)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: UiRepeatingStarsAnimation(
                        starCount: 14,
                        maxSize: 3,
                        color: UIColorsToken.yellow,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                // Golden light behind the art.
                PositionedDirectional(
                  start: -30,
                  top: -20,
                  child: IgnorePointer(
                    child: UICornerGlow(
                      diameter: 130,
                      blur: 40,
                      color: UIColorsToken.yellow.withValues(alpha: 0.28),
                    ),
                  ),
                ),
                Padding(
                  padding: compact
                      ? const EdgeInsets.fromLTRB(14, 10, 12, 10)
                      : const EdgeInsets.fromLTRB(16, 18, 14, 18),
                  child: Row(
                    children: [
                      SizedBox.square(dimension: compact ? 52 : 72, child: Center(child: art)),
                      const UISpace.horz(14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: typo.title.copyWith(color: UIColorsToken.white),
                                  ),
                                ),
                                if (badge != null) ...[
                                  const UISpace.horz(8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: UIColorsToken.bgTertiaryGreen,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      badge!,
                                      style: typo.bodySmall.copyWith(
                                        color: UIColorsToken.white,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const UISpace.vert(4),
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: typo.bodySmall.copyWith(color: UIColorsToken.textParagraph),
                            ),
                          ],
                        ),
                      ),
                      const UISpace.horz(8),
                      Icon(
                        rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                        color: UIColorsToken.textYellow,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gentle up-and-down float, for the art of a [UIFeatureCard].
class UIFloatingArt extends StatelessWidget {
  const UIFloatingArt({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    return child
        .animate(delay: delay, onPlay: (c) => c.repeat(reverse: true))
        .moveY(begin: 3, end: -3, duration: 1800.ms, curve: Curves.easeInOutSine);
  }
}

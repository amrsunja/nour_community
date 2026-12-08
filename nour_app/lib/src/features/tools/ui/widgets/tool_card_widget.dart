import 'package:flutter/material.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Grid cell for the Tools page: a dark [UICard] with a glowing illustration
/// (via [UIGlowingBlock] inside [UIToolCard]) and a label beneath.
///
/// Thin wrapper over [UIToolCard] that lets the card flex to the grid cell
/// (no fixed width/height) and exposes [onTap].
class ToolCardWidget extends StatelessWidget {
  const ToolCardWidget({super.key, required this.illustration, required this.label, this.onTap, this.badge});

  /// Tool illustration asset, e.g. `Assets.images.illustration15.image()`.
  final Widget illustration;
  final String label;
  final VoidCallback? onTap;

  /// Optional top-end badge (e.g. [ToolPremiumBadge]).
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final theme = UITheme.of(context);

    final card = UICard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      color: UIColorsToken.black80,
      disableBorder: true,
      shadows: [],
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: UIGlowingBlock(shadow: UIShadowToken.texts, child: illustration),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.typo.inter.title.copyWith(color: UIColorsToken.white),
          ),
        ],
      ),
    );

    if (badge == null) return card;
    return Stack(
      children: [
        Positioned.fill(child: card),
        PositionedDirectional(top: 6, end: 6, child: IgnorePointer(child: badge!)),
      ],
    );
  }
}

/// Premium crown on a tool tile (Figma Tools → "Dua wall", node 2516:47023):
/// 24×24, `--yellow---blur` background, radius 4, lucide/crown 12 #E8C570.
class ToolPremiumBadge extends StatelessWidget {
  const ToolPremiumBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(color: const Color(0x4DC59F54), borderRadius: BorderRadius.circular(4)),
      alignment: Alignment.center,
      child: UIIconsToken.toIcon(Assets.icons.duaWallCrown, color: UIColorsToken.textYellow, size: 12),
    );
  }
}

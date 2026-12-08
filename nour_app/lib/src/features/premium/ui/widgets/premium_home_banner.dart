import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../data/premium_repo.dart';
import '../../domain/premium_features.dart';
import '../state_management/premium_provider.dart';

/// Dashboard upsell (04 §6). Visible when Premium is sold, the user is free
/// and the banner wasn't dismissed in the last 7 days. Empty for Premium
/// users (no "thank you" banner) and for mosque accounts.
class PremiumHomeBanner extends HookConsumerWidget {
  const PremiumHomeBanner({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  static const hideFor = Duration(days: 7);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canSell = ref.watch(canSellPremiumProvider);
    final isPremium = ref.watch(isPremiumProvider);
    final activating = ref.watch(premiumProvider.select((s) => s.isActivating));
    final hidden = useState<bool?>(null); // null = loading the dismissal date

    useEffect(() {
      ref.read(premiumRepoProvider).bannerDismissedAt().then((at) {
        if (!context.mounted) return;
        hidden.value = at != null && DateTime.now().difference(at) < hideFor;
      });
      return null;
    }, const []);

    final visible = canSell && !isPremium && !activating && hidden.value == false;

    useEffect(() {
      if (visible) ref.read(analyticsRepoProvider).trackPremium(AnalyticsEvents.premiumBannerViewed);
      return null;
    }, [visible]);

    if (!visible) return const SizedBox.shrink();

    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final analytics = ref.read(analyticsRepoProvider);

    Future<void> dismiss() async {
      hidden.value = true;
      analytics.trackPremium(AnalyticsEvents.premiumBannerDismissed);
      await ref.read(premiumRepoProvider).dismissBanner();
    }

    void open() {
      analytics.trackPremium(AnalyticsEvents.premiumBannerTapped);
      ref.read(navigationServicesProvider).toPaywall(ctx: PaywallContext.homeBanner);
    }

    return Padding(
      padding: padding,
      child: UITap(
        onTap: open,
        child: UiRepeatShimerAnimation(
          sweepDuration: const Duration(milliseconds: 1800),
          pause: const Duration(milliseconds: 2600),
          color: UIColorsToken.white.withValues(alpha: 0.14),
          curve: Curves.easeInOut,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: UIColorsToken.bgPremiumBanner,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: UIColorsToken.white.withValues(alpha: 0.06)),
            ),
            child: Stack(
              children: [
                PositionedDirectional(
                  end: -18,
                  bottom: -26,
                  child: SizedBox.square(
                    dimension: 110,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        // Soft gold light behind the star, breathing slowly.
                        UICornerGlow(
                          diameter: 130,
                          blur: 36,
                          color: UIColorsToken.yellow.withValues(alpha: 0.5),
                        ).animate(onPlay: (c) => c.repeat(reverse: true)).fade(
                          begin: 0.45,
                          end: 1,
                          duration: 2400.ms,
                          curve: Curves.easeInOut,
                        ),
                        Assets.images.premiumStar.image(width: 110, height: 110, opacity: const AlwaysStoppedAnimation(0.95)),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 96, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.premium_banner_title, style: typo.inter.title.copyWith(color: UIColorsToken.white)),
                      const UISpace.vert(6),
                      Text(
                        l10n.premium_banner_subtitle,
                        style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph),
                      ),
                      const UISpace.vert(12),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l10n.premium_banner_cta, style: typo.inter.headline.copyWith(color: UIColorsToken.textYellow)),
                          const UISpace.horz(4),
                          const Icon(Icons.arrow_forward, size: 16, color: UIColorsToken.textYellow),
                        ],
                      ),
                    ],
                  ),
                ),
                PositionedDirectional(
                  top: 2,
                  end: 2,
                  child: Semantics(
                    button: true,
                    label: l10n.premium_banner_dismiss,
                    child: UITap(
                      onTap: dismiss,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(Icons.close, size: 16, color: UIColorsToken.white.withValues(alpha: 0.5)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: 350.ms).moveY(begin: 12, end: 0, curve: Curves.easeOutCubic);
  }
}

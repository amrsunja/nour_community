import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../domain/premium_features.dart';
import '../state_management/premium_provider.dart';

/// Dashboard upsell (04 §6), shown under the user's name in the greeting app
/// bar: a glowing, shimmering "Unlock Nour Premium" line that opens the
/// paywall. Replaces the former home banner card. Empty for Premium users,
/// while a purchase is activating, when Premium isn't sold and for mosque
/// accounts.
class PremiumUnlockLink extends HookConsumerWidget {
  const PremiumUnlockLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canSell = ref.watch(canSellPremiumProvider);
    final isPremium = ref.watch(isPremiumProvider);
    final activating = ref.watch(premiumProvider.select((s) => s.isActivating));
    final visible = canSell && !isPremium && !activating;

    useEffect(() {
      if (visible) ref.read(analyticsRepoProvider).trackPremium(AnalyticsEvents.premiumBannerViewed);
      return null;
    }, [visible]);

    if (!visible) return const SizedBox.shrink();

    final l10n = ref.watch(l10nProvider);
    final style = UITheme.of(context).typo.inter.bodySmall.copyWith(
      color: UIColorsToken.textYellow,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    final label = l10n.premium_banner_title;

    void open() {
      ref.read(analyticsRepoProvider).trackPremium(AnalyticsEvents.premiumBannerTapped);
      ref.read(navigationServicesProvider).toPaywall(ctx: PaywallContext.homeBanner);
    }

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: UITap(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Stack(
            children: [
              // Breathing golden glow: a blurred copy of the text behind it.
              Positioned.fill(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5, tileMode: TileMode.decal),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    style: style.copyWith(color: UIColorsToken.yellow),
                  ),
                ).animate(onPlay: (c) => c.repeat(reverse: true)).fade(
                  begin: 0.25,
                  end: 1,
                  duration: 1600.ms,
                  curve: Curves.easeInOut,
                ),
              ),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)
                  .animate(onPlay: (c) => c.repeat())
                  .shimmer(
                    delay: 1400.ms,
                    duration: 1600.ms,
                    color: UIColorsToken.white,
                    curve: Curves.easeInOut,
                  ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(duration: 400.ms).moveX(begin: -6, end: 0, curve: Curves.easeOutCubic);
  }
}

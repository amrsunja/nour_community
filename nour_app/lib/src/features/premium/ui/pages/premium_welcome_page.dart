import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/audio/app_sound.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/audio/sound_effect_provider.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/family/ui/widgets/family_seats_row.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';

import '../../domain/premium_features.dart';
import '../state_management/premium_provider.dart';
import '../widgets/premium_widgets.dart';

/// Shown once after a SERVER-confirmed purchase (04 §7).
/// Solo: unlocked features + "Start exploring". Family (Figma "Family plan
/// active"): seats + "Share invite link" → Family hub invite sheet.
@RoutePage()
class PremiumWelcomePage extends HookConsumerWidget {
  const PremiumWelcomePage({super.key, @QueryParam('plan') this.plan});

  final String? plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final nav = ref.read(navigationServicesProvider);
    final status = ref.watch(premiumProvider.select((s) => s.status));
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    final isFamily = status.isFamilyOwner || plan == 'family_annual' || plan == 'family_monthly';

    useEffect(() {
      HapticFeedback.mediumImpact();
      ref.read(soundEffectServiceProvider).play(AppSound.achievement1);
      ref.read(analyticsRepoProvider).trackPremiumWelcomeViewed(
            plan: status.plan ?? plan ?? 'unknown',
            isTrial: status.isTrial,
          );
      return null;
    }, const []);

    void done() {
      if (context.router.canPop()) {
        context.router.maybePop();
      } else {
        nav.toHome();
      }
    }

    Widget enter(Widget w, int ms) => reduceMotion
        ? w.animate().fadeIn(duration: 250.ms)
        : w
            .animate(delay: Duration(milliseconds: ms))
            .fadeIn(duration: 450.ms)
            .moveY(begin: 18, end: 0, curve: Curves.easeOutCubic);

    final star = Assets.images.premiumStar.image(height: 170, filterQuality: FilterQuality.medium);
    final badge = reduceMotion
        ? star
        : UiRepeatingStarsAnimation(
            child: star
                .animate()
                .scaleXY(begin: 0.4, end: 1, duration: 900.ms, curve: Curves.elasticOut)
                .fadeIn(duration: 400.ms)
                .then()
                .shimmer(duration: 1400.ms, color: UIColorsToken.white.withValues(alpha: 0.35)),
          );

    final profileName = ref.watch(profileProvider.select((p) => p.profile?.name));

    return PopScope(
      canPop: true,
      child: UIGradientLinedScaffold(
        body: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            children: [
              const Spacer(flex: 2),
              badge,
              const UISpace.vert(32),
              enter(
                Text(
                  isFamily ? l10n.premium_welcome_title_family : l10n.premium_welcome_title_solo,
                  textAlign: TextAlign.center,
                  style: typo.inter.display.copyWith(color: UIColorsToken.white, height: 1.15),
                ),
                300,
              ),
              const UISpace.vert(12),
              enter(
                Text(
                  isFamily
                      ? l10n.premium_welcome_subtitle_family
                      : status.isTrial
                          ? l10n.premium_welcome_subtitle_trial
                          : l10n.premium_welcome_subtitle_solo,
                  textAlign: TextAlign.center,
                  style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph),
                ),
                450,
              ),
              const UISpace.vert(32),
              if (isFamily)
                enter(FamilySeatsRow.preview(ownerName: profileName, ownerLabel: l10n.family_you), 600)
              else
                enter(PremiumBenefitsCard(benefits: benefitsFor(PaywallContext.settings), animate: !reduceMotion), 600),
              const Spacer(flex: 3),
              enter(
                UIButton.primary(
                  label: isFamily ? l10n.premium_welcome_cta_invite : l10n.premium_welcome_cta_explore,
                  assetIcon: isFamily ? UIIconsToken.icons.share : null,
                  iconAxis: UIButtonIconAxis.leading,
                  fullWidth: true,
                  onTap: () => isFamily ? nav.toFamilyHub(openInvite: true, replace: true) : done(),
                ),
                750,
              ),
              if (isFamily) ...[
                const UISpace.vert(6),
                enter(UIButton.textual(label: l10n.common_maybe_later, fullWidth: true, onTap: done), 850),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

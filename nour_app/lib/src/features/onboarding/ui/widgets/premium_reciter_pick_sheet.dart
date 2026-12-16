import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_widgets.dart';

/// Onboarding only: "`Reciter` is a Premium voice — choose him now, start
/// your free trial at the end of setup". Never navigates and never sells:
/// the purchase happens on the end-of-onboarding paywall (04 §4).
///
/// Returns `true` when the user keeps the Premium reciter as their pick.
abstract final class PremiumReciterPickSheet {
  static Future<bool> show(BuildContext context, ReciterType reciter) async {
    final res = await UIBottomSheet.show<bool>(
      context: context,
      builder: (_) => _Body(reciter: reciter),
    );
    return res ?? false;
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.reciter});

  final ReciterType reciter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final package = ref.watch(premiumProvider.select((s) => s.offering?.defaultPackage));
    final trialDays = (package?.showsTrial ?? false) ? package?.trialDays : null;

    Widget art = Assets.images.premiumReciters.image(height: 110);
    if (!reduceMotion) {
      art = art.animate().scaleXY(begin: 0.85, end: 1, duration: 450.ms, curve: Curves.easeOutBack).fadeIn();
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            art,
            const UISpace.vert(16),
            const PremiumBadge(),
            const UISpace.vert(12),
            Text(
              l10n.onboarding_reciter_pick_title(reciter.displayName),
              textAlign: TextAlign.center,
              style: typo.inter.largeTitle.copyWith(color: UIColorsToken.white),
            ),
            const UISpace.vert(12),
            Text(
              trialDays != null
                  ? l10n.onboarding_reciter_pick_desc_trial(trialDays)
                  : l10n.onboarding_reciter_pick_desc,
              textAlign: TextAlign.center,
              style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph),
            ),
            const UISpace.vert(24),
            UIButton.primary(
              label: l10n.onboarding_reciter_pick_cta(reciter.displayName),
              fullWidth: true,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const UISpace.vert(4),
            UIButton.textual(
              label: l10n.onboarding_reciter_pick_keep_free,
              fullWidth: true,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}

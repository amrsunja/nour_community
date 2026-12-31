import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../domain/premium_features.dart';
import '../state_management/premium_provider.dart';

/// Benefits sold by Premium. Only features that exist or are contractually
/// scheduled are listed (no AI assistant / Expert Quiz: out of scope).
enum PremiumBenefit { duaWall, reciters, widgets, family, quizHistory }

extension PremiumBenefitText on PremiumBenefit {
  String title(AppLocale l) => switch (this) {
        PremiumBenefit.duaWall => l.paywall_benefit_dua_wall,
        PremiumBenefit.reciters => l.paywall_benefit_reciters,
        PremiumBenefit.widgets => l.paywall_benefit_widgets,
        PremiumBenefit.family => l.paywall_benefit_family,
        PremiumBenefit.quizHistory => l.paywall_benefit_quiz_history,
      };

  String subtitle(AppLocale l) => switch (this) {
        PremiumBenefit.duaWall => l.paywall_benefit_dua_wall_desc,
        PremiumBenefit.reciters => l.paywall_benefit_reciters_desc,
        PremiumBenefit.widgets => l.paywall_benefit_widgets_desc,
        PremiumBenefit.family => l.paywall_benefit_family_desc,
        PremiumBenefit.quizHistory => l.paywall_benefit_quiz_history_desc,
      };
}

/// Benefits not shown anywhere yet because the feature isn't built.
/// Remove an entry once its feature ships.
const _hiddenBenefits = {PremiumBenefit.widgets};

/// Benefits for a paywall context, the context's own benefit first (04 §2.3).
List<PremiumBenefit> benefitsFor(PaywallContext ctx) {
  var first = switch (ctx) {
    PaywallContext.duaWall => PremiumBenefit.duaWall,
    PaywallContext.reciter => PremiumBenefit.reciters,
    PaywallContext.widget => PremiumBenefit.widgets,
    PaywallContext.family => PremiumBenefit.family,
    PaywallContext.quizHistory => PremiumBenefit.quizHistory,
    _ => PremiumBenefit.duaWall,
  };
  if (_hiddenBenefits.contains(first)) first = PremiumBenefit.duaWall;
  return [
    first,
    ...PremiumBenefit.values.where((b) => b != first && !_hiddenBenefits.contains(b)),
  ];
}

/// Crown + title + subtitle row (Figma "What you'll unlock").
class PremiumBenefitRow extends StatelessWidget {
  const PremiumBenefitRow({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Row(
      children: [
        Assets.images.premiumCrown.image(width: 36, height: 36, filterQuality: FilterQuality.medium),
        const UISpace.horz(14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: typo.inter.headline.copyWith(color: UIColorsToken.white)),
              const UISpace.vert(2),
              Text(subtitle, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Dark rounded card listing benefits.
class PremiumBenefitsCard extends StatelessWidget {
  const PremiumBenefitsCard({super.key, required this.benefits, this.rows, this.animate = true});

  /// Gap between two benefit rows (Figma: 12 px).
  static const double rowSpacing = 12;

  final List<PremiumBenefit> benefits;

  /// Ready-made rows (paywall copy from RevenueCat metadata). When set, they
  /// replace [benefits].
  final List<({String title, String subtitle})>? rows;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Consumer(builder: (context, ref, _) {
      final l10n = ref.watch(l10nProvider);
      return Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 18, 16, 18),
        decoration: BoxDecoration(
          color: UIColorsToken.bgSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: UIColorsToken.white.withValues(alpha: 0.06)),
        ),
        child: Column(
          children: [
            for (final (i, row) in (rows ??
                    [for (final b in benefits) (title: b.title(l10n), subtitle: b.subtitle(l10n))])
                .indexed) ...[
              if (i > 0) const UISpace.vert(rowSpacing),
              _maybeAnimate(PremiumBenefitRow(title: row.title, subtitle: row.subtitle), i),
            ],
          ],
        ),
      );
    });
  }

  Widget _maybeAnimate(Widget child, int i) {
    if (!animate) return child;
    return child
        .animate(delay: Duration(milliseconds: 60 * i))
        .fadeIn(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic)
        .moveY(begin: 16, end: 0, curve: Curves.easeOutCubic);
  }
}

/// Small "Premium" chip with a crown (locked items, settings rows).
class PremiumBadge extends StatelessWidget {
  const PremiumBadge({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Consumer(builder: (context, ref, _) {
      final l10n = ref.watch(l10nProvider);
      return Container(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 3, 8, 3),
        decoration: BoxDecoration(
          gradient: UIColorsToken.bgSecondYellow,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Assets.images.premiumCrown.image(width: 14, height: 14),
            const UISpace.horz(4),
            Text(
              label ?? l10n.premium_badge,
              style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textYellow, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    });
  }
}

/// Neutral state when Premium is not sold (kill switch): no paywall (03 §8).
abstract final class PremiumComingSoonSheet {
  static Future<void> show(BuildContext context) {
    return UIBottomSheet.show<void>(
      context: context,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final l10n = ref.watch(l10nProvider);
        final typo = UITheme.of(ctx).typo;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Assets.images.premiumStar.image(height: 96),
                const UISpace.vert(16),
                Text(
                  l10n.premium_coming_soon,
                  textAlign: TextAlign.center,
                  style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white),
                ),
                const UISpace.vert(8),
                Text(
                  l10n.premium_coming_soon_desc,
                  textAlign: TextAlign.center,
                  style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
                ),
                const UISpace.vert(24),
                UIButton.primary(label: l10n.premium_got_it, fullWidth: true, onTap: () => Navigator.of(ctx).pop()),
              ],
            ),
          ),
        );
      }),
    );
  }
}

/// Contextual teaser before the full paywall (Figma: "Share your dua with
/// the community", "Unlock your favorite reciters"). Resolves `true` when the
/// user wants to see the plans. Prices live on the full paywall, so the store
/// sheet never opens from here.
abstract final class PremiumTeaserSheet {
  static Future<bool> show(BuildContext context, PaywallContext ctx) async {
    final res = await UIBottomSheet.show<bool>(
      context: context,
      builder: (ctx2) => _TeaserBody(ctx: ctx),
    );
    return res ?? false;
  }
}

class _TeaserBody extends ConsumerWidget {
  const _TeaserBody({required this.ctx});

  final PaywallContext ctx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final offering = ref.watch(premiumProvider.select((s) => s.offering));
    final trial = offering?.defaultPackage?.showsTrial ?? false;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    final (Widget art, String title, List<(String, String)> rows) = switch (ctx) {
      PaywallContext.reciter => (
          Assets.images.premiumReciters.image(height: 120),
          l10n.paywall_teaser_reciter_title,
          [
            (l10n.paywall_teaser_reciter_1, l10n.paywall_teaser_reciter_1_desc),
            (l10n.paywall_teaser_reciter_2, l10n.paywall_teaser_reciter_2_desc),
            (l10n.paywall_teaser_reciter_3, l10n.paywall_teaser_reciter_3_desc),
          ],
        ),
      _ => (
          Assets.images.illustration19.image(height: 120),
          l10n.paywall_teaser_dua_title,
          [
            (l10n.paywall_teaser_dua_1, l10n.paywall_teaser_dua_1_desc),
            (l10n.paywall_teaser_dua_2, l10n.paywall_teaser_dua_2_desc),
            (l10n.paywall_teaser_dua_3, l10n.paywall_teaser_dua_3_desc),
          ],
        ),
    };

    Widget artWidget = art;
    if (!reduceMotion) {
      artWidget = art.animate().scaleXY(begin: 0.85, end: 1, duration: 450.ms, curve: Curves.easeOutBack).fadeIn();
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            artWidget,
            const UISpace.vert(20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: typo.inter.largeTitle.copyWith(color: UIColorsToken.white),
            ),
            const UISpace.vert(24),
            for (final (t, d) in rows) ...[
              PremiumBenefitRow(title: t, subtitle: d),
              const UISpace.vert(16),
            ],
            const UISpace.vert(8),
            UIButton.primary(
              label: trial ? l10n.paywall_teaser_cta_trial : l10n.paywall_teaser_cta_plans,
              fullWidth: true,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const UISpace.vert(4),
            UIButton.textual(
              label: l10n.common_maybe_later,
              fullWidth: true,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}

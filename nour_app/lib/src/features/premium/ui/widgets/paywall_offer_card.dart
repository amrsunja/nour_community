import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/paywall_package_model.dart';

/// Localized "/year", "/month" suffixes for store prices.
String periodSuffix(AppLocale l, BillingPeriod p) => switch (p) {
      BillingPeriod.year => l.paywall_per_year,
      BillingPeriod.month => l.paywall_per_month,
      BillingPeriod.week => l.paywall_per_week,
      BillingPeriod.unknown => '',
    };

/// One selectable offer (Figma "Yearly / Monthly / Family"). Prices are the
/// store strings only; the BILLED amount is the most prominent (04 §2).
class PaywallOfferCard extends ConsumerWidget {
  const PaywallOfferCard({
    super.key,
    required this.package,
    required this.selected,
    required this.onTap,
    this.savingsPercent,
    this.enabled = true,
  });

  final PaywallPackageModel package;
  final bool selected;
  final VoidCallback onTap;
  final int? savingsPercent;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    final name = switch (package.kind) {
      PaywallPackageKind.annual => l10n.paywall_offer_annual,
      PaywallPackageKind.monthly => l10n.paywall_offer_monthly,
      PaywallPackageKind.familyAnnual => l10n.paywall_offer_family,
    };

    final suffix = periodSuffix(l10n, package.period);
    final mainPrice = package.showsIntroPrice
        ? '${package.introPriceString}$suffix'
        : '${package.priceString}$suffix';

    final String? secondary = switch (package.kind) {
      _ when package.showsIntroPrice =>
        l10n.paywall_intro_then(package.introPriceString!, '${package.priceString}$suffix'),
      PaywallPackageKind.annual when package.pricePerMonthString != null =>
        l10n.paywall_annual_per_month(package.pricePerMonthString!),
      _ => null,
    };

    final badge = switch (package.kind) {
      PaywallPackageKind.annual when savingsPercent != null => l10n.paywall_badge_save(savingsPercent!),
      PaywallPackageKind.annual => l10n.paywall_badge_best_value,
      _ => null,
    };

    final card = AnimatedScale(
      scale: selected && !reduceMotion ? 1.02 : 1,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 16, 14, 14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xff252219) : UIColorsToken.bgSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? UIColorsToken.textYellow : UIColorsToken.white.withValues(alpha: 0.06),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _Radio(selected: selected),
                const UISpace.horz(10),
                Flexible(
                  child: Text(
                    name,
                    style: typo.inter.title.copyWith(color: UIColorsToken.white),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (package.kind.isFamily) ...[
                  const UISpace.horz(8),
                  _Chip(label: l10n.paywall_badge_family_people(5), outlined: true),
                ],
                const Spacer(),
                Text(
                  mainPrice,
                  style: typo.inter.title.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            if (secondary != null) ...[
              const UISpace.vert(10),
              Text(secondary, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph)),
            ],
          ],
        ),
      ),
    );

    return Semantics(
      selected: selected,
      button: true,
      label: '$name, $mainPrice',
      child: UITap(
        onTap: enabled ? onTap : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(padding: EdgeInsets.only(top: badge != null ? 8 : 0), child: card),
            if (badge != null)
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: Center(child: _Chip(label: badge)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: selected ? UIColorsToken.bgPriYellow : null,
        border: selected ? null : Border.all(color: UIColorsToken.stroke, width: 1.5),
      ),
      child: AnimatedScale(
        scale: selected ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutBack,
        child: const Icon(Icons.check, size: 12, color: UIColorsToken.black),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.outlined = false});
  final String label;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        gradient: outlined ? null : UIColorsToken.bgPriYellow,
        borderRadius: BorderRadius.circular(20),
        border: outlined ? Border.all(color: UIColorsToken.textYellow.withValues(alpha: 0.6)) : null,
      ),
      child: Text(
        label,
        style: typo.inter.smallCaption.copyWith(
          color: outlined ? UIColorsToken.textYellow : UIColorsToken.black,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

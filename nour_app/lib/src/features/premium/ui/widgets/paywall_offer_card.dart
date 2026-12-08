import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/paywall_copy_model.dart';
import '../../data/models/paywall_package_model.dart';

/// Family size shown when the offering metadata doesn't set `members`:
/// owner + 4 members (decision D8). Display only.
const int kDefaultFamilyPeople = 5;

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
    this.comparePriceString,
    this.copy,
    this.enabled = true,
  });

  /// Labels from the RevenueCat offering metadata for this package. Any
  /// missing or unresolvable text falls back to the ARB string.
  final PaywallPackageCopy? copy;

  final PaywallPackageModel package;
  final bool selected;
  final VoidCallback onTap;
  final int? savingsPercent;

  /// Price shown struck through under the current price: what the same
  /// period costs without the discount (e.g. 12 months at the monthly price).
  /// Ignored when the package has an intro price: the renewal price is used.
  final String? comparePriceString;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    final lang = l10n.localeName;
    final suffix = periodSuffix(l10n, package.period);
    final mainPrice = package.showsIntroPrice
        ? '${package.introPriceString}$suffix'
        : '${package.priceString}$suffix';
    final members = copy?.members ?? kDefaultFamilyPeople;

    // Values the metadata templates may reference. All come from the store
    // (or the computed savings); null = not applicable → ARB fallback.
    final args = <String, String?>{
      'price': '${package.priceString}$suffix',
      'intro_price': package.showsIntroPrice ? package.introPriceString : null,
      'price_per_month': package.pricePerMonthString,
      'percent': savingsPercent?.toString(),
      'days': package.showsTrial ? package.trialDays?.toString() : null,
      'count': '$members',
    };

    final name = copy?.name?.format(lang, args) ??
        switch (package.kind) {
          PaywallPackageKind.annual => l10n.paywall_offer_annual,
          PaywallPackageKind.monthly => l10n.paywall_offer_monthly,
          PaywallPackageKind.familyAnnual => l10n.paywall_offer_family,
        };

    final String? secondary = copy?.note?.format(lang, args) ??
        switch (package.kind) {
          _ when package.showsIntroPrice =>
            l10n.paywall_intro_then(package.introPriceString!, '${package.priceString}$suffix'),
          PaywallPackageKind.annual when package.pricePerMonthString != null =>
            l10n.paywall_annual_per_month(package.pricePerMonthString!),
          _ => null,
        };

    final String? badge = copy?.badge?.format(lang, args) ??
        switch (package.kind) {
          PaywallPackageKind.annual when savingsPercent != null => l10n.paywall_badge_save(savingsPercent!),
          PaywallPackageKind.annual => l10n.paywall_badge_best_value,
          _ => null,
        };

    final String? chip = copy?.chip?.format(lang, args) ??
        (package.kind.isFamily ? l10n.paywall_badge_family_people(members) : null);

    // Struck-through price under the current one: the renewal price when an
    // intro price applies, otherwise the undiscounted comparison (if any).
    final struck = package.showsIntroPrice
        ? '${package.priceString}$suffix'
        : (comparePriceString != null ? '$comparePriceString$suffix' : null);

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
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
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
                      if (chip != null) ...[
                        const UISpace.horz(8),
                        _Chip(label: chip, outlined: true),
                      ],
                    ],
                  ),
                ),
                const UISpace.horz(8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      mainPrice,
                      style: typo.inter.title.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600),
                    ),
                    if (struck != null)
                      Text(
                        struck,
                        style: typo.inter.bodySmall.copyWith(
                          color: UIColorsToken.textParagraph,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: UIColorsToken.textParagraph,
                        ),
                      ),
                  ],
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
        child: const Icon(Icons.check, size: 12, color: UIColorsToken.white),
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
        // Members chip: soft yellow tint. Badge: gold gradient.
        color: outlined ? UIColorsToken.yellow.withValues(alpha: 0.5) : null,
        gradient: outlined ? null : UIColorsToken.bgPriYellow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: typo.inter.smallCaption.copyWith(
          fontSize: 10,
          color: UIColorsToken.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

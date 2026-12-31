import 'package:equatable/equatable.dart';

import 'paywall_copy_model.dart';

/// Which plan a package sells (independent of the store identifiers).
enum PaywallPackageKind {
  annual,
  monthly,
  familyAnnual;

  String get analyticsName => switch (this) {
        PaywallPackageKind.annual => 'premium_annual',
        PaywallPackageKind.monthly => 'premium_monthly',
        PaywallPackageKind.familyAnnual => 'family_annual',
      };

  String get plan => analyticsName;

  bool get isFamily => this == PaywallPackageKind.familyAnnual;
}

enum BillingPeriod { week, month, year, unknown }

/// App-level view of a RevenueCat package. Every price string comes from the
/// store (`priceString`, intro price) — prices are NEVER formatted from
/// hardcoded numbers (04 §2, R4.5).
class PaywallPackageModel extends Equatable {
  const PaywallPackageModel({
    required this.id,
    required this.kind,
    required this.productId,
    required this.priceString,
    required this.price,
    required this.currencyCode,
    required this.period,
    this.pricePerMonthString,
    this.hasFreeTrial = false,
    this.trialDays,
    this.introPriceString,
    this.introPeriod,
    this.trialEligible = true,
  });

  /// RevenueCat package identifier (`$rc_annual`, `family_annual`, …).
  final String id;
  final PaywallPackageKind kind;

  /// Store product id (Android: `subscription:basePlan`).
  final String productId;
  final String priceString;
  final double price;
  final String currencyCode;
  final BillingPeriod period;
  final String? pricePerMonthString;

  /// The product carries a FREE intro phase (trial).
  final bool hasFreeTrial;
  final int? trialDays;

  /// Paid intro phase (Family launch price), e.g. "69,99 €".
  final String? introPriceString;
  final BillingPeriod? introPeriod;

  /// iOS eligibility (checkTrialOrIntroductoryPriceEligibility). Android:
  /// the store only returns offers the user is eligible for.
  final bool trialEligible;

  bool get showsTrial => hasFreeTrial && trialEligible;
  bool get showsIntroPrice => introPriceString != null && trialEligible;

  PaywallPackageModel copyWith({bool? trialEligible}) => PaywallPackageModel(
        id: id,
        kind: kind,
        productId: productId,
        priceString: priceString,
        price: price,
        currencyCode: currencyCode,
        period: period,
        pricePerMonthString: pricePerMonthString,
        hasFreeTrial: hasFreeTrial,
        trialDays: trialDays,
        introPriceString: introPriceString,
        introPeriod: introPeriod,
        trialEligible: trialEligible ?? this.trialEligible,
      );

  @override
  List<Object?> get props => [
        id,
        kind,
        productId,
        priceString,
        price,
        currencyCode,
        period,
        pricePerMonthString,
        hasFreeTrial,
        trialDays,
        introPriceString,
        introPeriod,
        trialEligible,
      ];
}

/// The offering shown on the paywall.
class PaywallOfferingModel extends Equatable {
  const PaywallOfferingModel({
    required this.id,
    required this.packages,
    this.highlightPackageId,
    this.showFamily = true,
    this.copy = PaywallCopyModel.empty,
  });

  final String id;
  final List<PaywallPackageModel> packages;

  /// From offering metadata `{ "highlight": "$rc_annual" }` (03 §2.4).
  final String? highlightPackageId;
  final bool showFamily;

  /// Paywall wording from offering metadata `copy` (09 §C6), ARB fallback.
  final PaywallCopyModel copy;

  PaywallPackageModel? byKind(PaywallPackageKind kind) {
    for (final p in packages) {
      if (p.kind == kind) return p;
    }
    return null;
  }

  /// Pre-selected package: metadata highlight, else annual, else first.
  PaywallPackageModel? get defaultPackage {
    for (final p in packages) {
      if (p.id == highlightPackageId) return p;
    }
    return byKind(PaywallPackageKind.annual) ?? (packages.isEmpty ? null : packages.first);
  }

  /// `round((1 - annual / (monthly × 12)) × 100)` from store prices, or null
  /// when not computable / not a saving.
  int? get annualSavingsPercent => savingsPercent(
        annual: byKind(PaywallPackageKind.annual)?.price,
        monthly: byKind(PaywallPackageKind.monthly)?.price,
      );

  static int? savingsPercent({double? annual, double? monthly}) {
    if (annual == null || monthly == null || monthly <= 0 || annual <= 0) return null;
    final pct = ((1 - annual / (monthly * 12)) * 100).round();
    return pct > 0 ? pct : null;
  }

  @override
  List<Object?> get props => [id, packages, highlightPackageId, showFamily, copy];
}

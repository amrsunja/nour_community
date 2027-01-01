import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';

import '../../domain/premium_features.dart';
import '../state_management/premium_provider.dart';
import 'premium_widgets.dart';

/// THE single Premium gate (docs/v2_premium/04 §5). Every Premium check goes
/// through a [PremiumFeature]. For hard-gated features the backend re-checks
/// with fn_is_premium: this is UX only.
final premiumGateProvider = Provider((ref) => PremiumGateController(ref));

class PremiumGateController {
  PremiumGateController(this.ref);

  final Ref ref;

  bool isUnlocked(PremiumFeature feature) => ref.read(isPremiumProvider);

  /// Runs [onAllowed] when unlocked. Otherwise opens the contextual paywall
  /// (teaser first for Dua Wall / Reciters) and continues the action after a
  /// server-confirmed purchase. When Premium isn't sold → "Coming soon".
  /// Returns whether [onAllowed] ran.
  Future<bool> run(
    BuildContext context,
    PremiumFeature feature, {
    required FutureOr<void> Function() onAllowed,
  }) async {
    if (ref.read(isPremiumProvider)) {
      await onAllowed();
      return true;
    }

    unawaited(ref.read(analyticsRepoProvider).trackPremiumGateBlocked(feature.analyticsName));

    // The paywall lives under Home, behind AuthGuard: opening it before the
    // onboarding is completed bounces the whole app back to the onboarding.
    // Onboarding screens offer Premium through their own sheet instead, and
    // the purchase happens on the end-of-onboarding paywall (04 §4).
    final profile = ref.read(profileProvider).profile;
    if (profile != null && !profile.isMosqueAccount && !profile.onboardingCompleted) return false;

    if (!ref.read(canSellPremiumProvider)) {
      if (context.mounted) await PremiumComingSoonSheet.show(context);
      return false;
    }

    if (feature.paywall.hasTeaser) {
      if (!context.mounted) return false;
      final wantsPlans = await PremiumTeaserSheet.show(context, feature.paywall);
      if (!wantsPlans) return false;
    }

    final nav = ref.read(navigationServicesProvider);
    final result = await nav.toPaywall(ctx: feature.paywall, fromGate: true);
    final unlocked = result == PaywallResult.purchased ||
        result == PaywallResult.restored ||
        ref.read(isPremiumProvider);
    if (!unlocked) return false;

    await nav.toPremiumWelcome(plan: ref.read(premiumProvider).status.plan);
    await onAllowed();
    return true;
  }
}

/// Declarative gate:
/// ```dart
/// PremiumGate(
///   feature: PremiumFeature.premiumReciter,
///   builder: (context, isUnlocked) => ReciterTile(locked: !isUnlocked),
/// )
/// ```
class PremiumGate extends ConsumerWidget {
  const PremiumGate({super.key, required this.feature, required this.builder});

  final PremiumFeature feature;
  final Widget Function(BuildContext context, bool isUnlocked) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) => builder(context, ref.watch(isPremiumProvider));
}

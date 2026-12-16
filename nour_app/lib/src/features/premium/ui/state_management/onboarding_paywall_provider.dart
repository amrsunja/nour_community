import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/routing/deep_links_services.dart';
import 'package:nour/src/core/utils/enums/account_type.dart';
import 'package:nour/src/features/family/domain/pending_family_invite.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';

import '../../data/premium_repo.dart';
import '../../domain/premium_features.dart';
import 'premium_provider.dart';
import 'reciter_wish_provider.dart';

final onboardingCompletionProvider = Provider((ref) => OnboardingCompletion(ref));

/// What happens right after the last onboarding screen (04 §4.1, 05 §6.4):
///   1. a pending family invite → Home + join preview (no paywall: the user is
///      about to get Premium through the family);
///   2. else the end-of-onboarding paywall when [shouldShowPaywall]: once in
///      a lifetime, or again when the user picked a Premium reciter during
///      this onboarding (the paywall then leads with that pick);
///   3. else Home (+ the existing sign-in prompt for anonymous users).
/// Closing the paywall goes straight Home: no sign-in prompt right after a
/// "no", one ask at a time.
/// Never blocks onboarding: any failure falls back to plain Home.
class OnboardingCompletion {
  OnboardingCompletion(this.ref);
  final Ref ref;

  static const offeringsBudget = Duration(seconds: 2);

  Future<void> finish() async {
    final nav = ref.read(navigationServicesProvider);
    final email = supabaseClient.auth.currentUser?.email;
    final needToSignIn = email == null || email.isEmpty;

    final pending = await ref.read(pendingFamilyInviteProvider).read();
    if (pending != null) {
      nav.toHome();
      nav.toFamilyJoin(code: pending.code, entry: 'onboarding');
      return;
    }

    final hasWish = ref.read(reciterWishProvider) != null;
    if (await _shouldShowPaywall(hasWish: hasWish)) {
      final marked = await ref.read(premiumRepoProvider).markOnboardingPaywallShown();
      final ok = marked.when((_) => true, (_) => false);
      if (ok) {
        ref.read(profileProvider.notifier).setOnboardingPaywallShown(DateTime.now());
        await nav.toPaywall(ctx: PaywallContext.onboarding, overHome: true);
        unawaited(ref.read(deepLinksServicesProvider).flushPending());
        return;
      }
    }

    nav.toHome(openSignIn: needToSignIn);
    unawaited(ref.read(deepLinksServicesProvider).flushPending());
  }

  /// 04 §4.2 — every condition must hold.
  Future<bool> _shouldShowPaywall({required bool hasWish}) async {
    final config = ref.read(appConfigProvider);
    if (!config.premiumEnabled || !config.onboardingPaywallEnabled) return false;
    if (ref.read(isPremiumProvider)) return false;
    final profile = ref.read(profileProvider).profile;
    if (profile == null || profile.accountType != AccountType.user) return false;
    // A Premium reciter picked during this onboarding is an explicit ask:
    // it brings the paywall back even if it was already shown once.
    if (profile.onboardingPaywallShownAt != null && !hasWish) return false;

    // Offerings must be ready within 2 s, otherwise skip silently (and do
    // NOT mark it shown).
    final premium = ref.read(premiumProvider.notifier);
    if (ref.read(premiumProvider).offering == null) {
      try {
        await premium.prefetchOffering(force: true).timeout(offeringsBudget);
      } on TimeoutException {
        return false;
      }
    }
    return ref.read(premiumProvider).offering != null;
  }
}

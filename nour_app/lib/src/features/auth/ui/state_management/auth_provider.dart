import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/core/utils/typedefs.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/routing/deep_links_services.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/mosque_onboarding/data/datasources/mosque_onboarding_local_datasource.dart';
import 'package:nour/src/features/mosque_onboarding/data/models/mosque_onboarding_draft.dart';
import 'package:nour/src/features/mosques/data/mosque_repo.dart';
import 'package:nour/src/features/family/ui/state_management/family_provider.dart';
import 'package:nour/src/features/home_widgets/ui/state_management/home_widgets_provider.dart';
import 'package:nour/src/features/legal/data/legal_repo.dart';
import 'package:nour/src/features/legal/domain/legal_context.dart';
import 'package:nour/src/features/mosques/ui/state_management/my_mosque_provider.dart';
import 'package:nour/src/features/mosques/ui/state_management/my_mosques_provider.dart';
import 'package:nour/src/features/notifications/ui/state_management/push_provider.dart';
import 'package:nour/src/features/onboarding/domain/onboarding_step.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_wish_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/reward_provider.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';

import '../../data/auth_repo.dart';
import 'auth_state.dart';

/// Outcome of [AuthPresenter.connectEmail].
/// [routed] = signed in and [AuthPresenter] already navigated (mosque account
/// or mosque registration) — the caller must not pop.
enum EmailConnectResult { linked, otpSent, failed, routed }

final authProvider = StateNotifierProvider<AuthPresenter, AuthState>((ref) {
  return AuthPresenter(
    repo: ref.read(authRepoProvider),
    appEvents: ref.read(appEventProvider),
    locale: ref.read(l10nProvider),
    ref: ref
  );
});

/// Read-only snapshot of the active Supabase session, recomputed whenever
/// [authProvider] mutates (sign-in, link, logout). Lets the UI branch on
/// anonymous vs. connected without leaking the data layer into widgets.
final authSessionProvider = Provider<AuthSession>((ref) {
  ref.watch(authProvider);
  final repo = ref.read(authRepoProvider);
  return AuthSession(
    isAnonymous: repo.isAnonymousSession(),
    email: repo.currentEmail(),
    isAppleAccount: repo.isAppleAccount(),
  );
});

class AuthSession {
  final bool isAnonymous;
  final String? email;

  /// Sign in with Apple is linked: the app must not ask for the name or email
  /// again, even when Apple did not return them (App Review guideline 4).
  final bool isAppleAccount;

  const AuthSession({
    required this.isAnonymous,
    this.email,
    this.isAppleAccount = false,
  });
}

class AuthPresenter extends Presenter<AuthState> {
  final AuthRepo repo;
  final AppEvents appEvents;
  final AppLocale locale;
  final Ref ref;

  AuthPresenter({
    required this.repo,
    required this.appEvents,
    required this.locale,
    required this.ref,
  }) : super(AuthState(
      isLoading: false,
      isAuthenticated: false,
    ));

  Future<bool> signInAnonymously() async {
    final response = await repo.signInAnonymously();

    return response.when(
      (s) async {
        talker.info('Signed in anonime session');
        return true;
      },
      (error) {
        appEvents.send(ShowErrorEvent(error));
        return false;
      }
    );
  }

  /// Mosque-manager onboarding draft waiting for an account (§3.1). Set by
  /// the mosque onboarding "account" step right before sign-in / sign-up so
  /// [_afterLogin] can register the mosque once the session exists.
  MosqueOnboardingDraft? _pendingMosqueDraft;

  void setPendingMosqueDraft(MosqueOnboardingDraft? draft) {
    _pendingMosqueDraft = draft;
  }

  /// App bootstrap.
  ///
  /// * A session exists → load the profile (+ the managed mosque for mosque
  ///   accounts) and mark authenticated; [AuthGuard] routes by account type.
  /// * No session → stay unauthenticated. [AuthGuard] shows the Welcome /
  ///   profile-type screens; the anonymous session is only created when the
  ///   user picks "worshipper" ([startAsWorshipper]). Mosque accounts are
  ///   never anonymous.
  Future<void> authorization() async {
    final response = await repo.isAuthenticated();

    await response.when(
      (hasSession) async {
        if (!hasSession) {
          state = state.copyWith(isAuthenticated: false);
          return;
        }

        final r2 = await ref.read(profileProvider.notifier).initProfile();

        if (!r2) {
          await repo.logout();
          state = state.copyWith(isAuthenticated: false);
          return;
        }

        await _fillNameFromAccount();
        await _loadMyMosqueIfNeeded();
        state = state.copyWith(isAuthenticated: true);
        _identify();
        unawaited(ref.read(pushProvider.notifier).syncToken());
      },
      (error) {
        appEvents.send(ShowErrorEvent(error));
        state = state.copyWith(isAuthenticated: false);
      }
    );
  }

  /// "I am a worshipper".
  ///
  /// * No session → anonymous session + profile, then onboarding.
  /// * Existing session (user came back to the profile-type screen from the
  ///   onboarding) → nothing to create, just resume where they were.
  ///
  /// The persisted onboarding step is bumped to [OnboardingStep.first] so the
  /// onboarding never lands on the Welcome / profile-type indices again.
  Future<bool> startAsWorshipper() async {
    if (state.isLoading) return false;
    state = state.copyWith(isLoading: true);

    final hadSession = state.isAuthenticated;
    if (!hadSession) {
      final ok = await signInAnonymously();
      if (!ok) {
        state = state.copyWith(isLoading: false);
        return false;
      }
      final r2 = await ref.read(profileProvider.notifier).initProfile();
      if (!r2) {
        await repo.logout();
        state = state.copyWith(isLoading: false, isAuthenticated: false);
        return false;
      }
    }

    // Proof of acceptance (terms, privacy, art. 9 consent) given on the
    // profile-type screen. Required: a brand-new anonymous session is
    // dropped on failure so no account exists without it.
    if (!await _acceptLegalTerms(LegalContext.worshipper)) {
      if (!hadSession) await _endSession(delete: true);
      state = state.copyWith(isLoading: false);
      return false;
    }

    await ref.read(mosqueOnboardingLocalDataProvider).clear();

    final profile = ref.read(profileProvider).profile;
    if (profile?.isMosqueAccount ?? false) {
      // Should not happen (guarded elsewhere) — never downgrade a mosque account.
      state = state.copyWith(isLoading: false, isAuthenticated: true);
      ref.read(navigationServicesProvider).toMosqueAdminOrReview();
      return true;
    }
    if (profile != null &&
        !profile.onboardingCompleted &&
        profile.lastOnboardingScreen < OnboardingStep.first) {
      await ref.read(profileProvider.notifier).updateLastOnboardingScreen(OnboardingStep.first);
    }

    state = state.copyWith(isLoading: false, isAuthenticated: true);
    if (!hadSession) {
      _identify();
      unawaited(ref.read(pushProvider.notifier).syncToken());
    }
    final nav = ref.read(navigationServicesProvider);
    (profile?.onboardingCompleted ?? false) ? nav.toHome() : nav.toOnboarding();
    return true;
  }

  /// "I am a mosque manager".
  ///
  /// Mosque accounts are never anonymous, so any session created by
  /// [startAsWorshipper] is dropped first: an anonymous session is deleted
  /// server-side (no orphan `auth.users` row), a permanent worshipper account
  /// is only signed out. Then the sessionless mosque onboarding starts with an
  /// empty draft.
  Future<bool> startAsMosqueManager() async {
    if (state.isLoading) return false;
    state = state.copyWith(isLoading: true);

    if (state.isAuthenticated) {
      final ok = await _endSession(delete: repo.isAnonymousSession());
      if (!ok) {
        state = state.copyWith(isLoading: false);
        return false;
      }
    }

    await ref.read(mosqueOnboardingLocalDataProvider).write(MosqueOnboardingDraft.empty);
    state = state.copyWith(isLoading: false, isAuthenticated: false);
    ref.read(navigationServicesProvider).toMosqueOnboarding();
    return true;
  }

  /// Shared tail of [logout] / [deleteUser] / [startAsMosqueManager].
  /// Does NOT touch [AuthState.isLoading].
  Future<bool> _endSession({required bool delete}) async {
    // Only their owner can send the tasbih taps made in the home-screen widget.
    await ref.read(homeWidgetsProvider.notifier).flushBeforeSignOut();
    await ref.read(pushProvider.notifier).revoke();
    // Premium: clear the previous user's cached status + RevenueCat logOut (R4.2).
    await ref.read(premiumProvider.notifier).reset();
    final response = delete ? await repo.deleteUser() : await repo.logout();

    return response.when(
      (_) {
        ref.read(analyticsRepoProvider).trackLogout();
        ref.read(analyticsRepoProvider).identifyUser(userId: null);
        ref.read(myMosqueProvider.notifier).clear();
        // Nothing of the previous user may survive the session: guards and
        // the onboarding would otherwise act on a profile that no longer
        // has a session behind it ("not connected" on every save).
        ref.read(profileProvider.notifier).clear();
        ref.read(rewardProvider.notifier).clear();
        ref.read(myMosquesProvider.notifier).clear();
        ref.read(familyProvider.notifier).clear();
        ref.invalidate(reciterWishProvider);
        state = state.copyWith(isAuthenticated: false);
        unawaited(ref.read(homeWidgetsProvider.notifier).clear());
        return true;
      },
      (error) {
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Records on the server that the current user accepted the legal texts
  /// for [context]. Shows the error and returns false on failure.
  Future<bool> _acceptLegalTerms(LegalContext context) async {
    final res = await ref.read(legalRepoProvider).acceptTerms(
          context: context,
          locale: ref.read(l10nProvider).localeName,
        );
    return res.when((_) => true, (error) {
      appEvents.send(ShowErrorEvent(error));
      return false;
    });
  }

  /// Uses the name of the connected Google / Apple account when the profile
  /// has none. A name typed by the user is never replaced.
  Future<void> _fillNameFromAccount() async {
    final name = await repo.resolveAccountName();
    if (name == null) return;
    await ref.read(profileProvider.notifier).fillMissingName(name);
  }

  Future<void> _loadMyMosqueIfNeeded() async {
    final profile = ref.read(profileProvider).profile;
    if (profile?.isMosqueAccount ?? false) {
      await ref.read(myMosqueProvider.notifier).load(silent: true);
    } else {
      ref.read(myMosqueProvider.notifier).clear();
    }
  }

  void _identify() {
    unawaited(ref.read(appConfigProvider.notifier).load());
    // RevenueCat is configured only now that the Supabase session exists,
    // with appUserID = auth.uid() (D3 / R4.2). Mosque accounts never buy.
    _startPremium();
    final isAnon = repo.isAnonymousSession();
    ref.read(analyticsRepoProvider).identifyUser(
          userId: supabaseClient.auth.currentUser?.id,
          isAnonymous: isAnon,
        );
    ref.read(analyticsRepoProvider).trackLogin(
          method: isAnon ? 'anonymous' : 'email',
        );
  }

  void _startPremium() {
    final profile = ref.read(profileProvider).profile;
    if (profile?.isMosqueAccount ?? false) return;
    unawaited(ref.read(premiumProvider.notifier).start());
    // Alive for the session: applies an onboarding reciter pick as soon as
    // the server confirms Premium, from any paywall.
    ref.read(reciterWishProvider);
  }

  /// Post-login routing (§3.1). Called after every successful sign-in / link.
  ///
  /// Returns `true` when the caller may continue its own flow (worshipper
  /// account: the sign-in page simply closes). Returns `false` when this
  /// method already navigated away (mosque account, or a mosque just
  /// registered) — the caller must not pop.
  Future<bool> _afterLogin() async {
    final ok = await ref.read(profileProvider.notifier).initProfile();
    if (!ok) return false;
    await _fillNameFromAccount();
    unawaited(ref.read(pushProvider.notifier).syncToken());
    unawaited(ref.read(appConfigProvider.notifier).load());
    // Same uid after an anonymous → linked upgrade; a different uid after an
    // OTP sign-in into an existing account → RevenueCat logIn + fresh status.
    _startPremium();

    final profile = ref.read(profileProvider).profile!;
    final draftStore = ref.read(mosqueOnboardingLocalDataProvider);
    final nav = ref.read(navigationServicesProvider);
    final draft = _pendingMosqueDraft;

    // A draft only exists after the profile-type screen, where the mosque
    // manager accepted the terms, the Mosque Partner Terms and the DPA:
    // record it now that the account exists, before anything else.
    if (draft != null && !await _acceptLegalTerms(LegalContext.mosque)) {
      state = state.copyWith(isAuthenticated: false);
      return false;
    }

    if (profile.isMosqueAccount) {
      // Existing mosque account (from either onboarding flow).
      _pendingMosqueDraft = null;
      await draftStore.clear();
      await ref.read(myMosqueProvider.notifier).load(silent: true);
      state = state.copyWith(isAuthenticated: true);
      nav.toMosqueAdminOrReview();
      return false;
    }

    if (draft != null && !profile.onboardingCompleted) {
      // Brand-new account created by the mosque onboarding → register it.
      final res = await ref.read(mosqueRepoProvider).registerMosque(draft);
      final registered = res.when((_) => true, (error) {
        appEvents.send(ShowErrorEvent(error));
        return false;
      });
      if (!registered) {
        // Keep the draft; the user stays on the account step and can retry.
        state = state.copyWith(isAuthenticated: false);
        return false;
      }
      _pendingMosqueDraft = null;
      await draftStore.clear();
      await ref.read(profileProvider.notifier).initProfile();
      await ref.read(myMosqueProvider.notifier).load(silent: true);
      state = state.copyWith(isAuthenticated: true);
      nav.toMosqueReview();
      return false;
    }

    // Existing worshipper (or anonymous session just made permanent).
    if (draft != null) {
      // Came from the mosque onboarding but logged into a worshipper
      // account: discard the draft and continue as a worshipper.
      _pendingMosqueDraft = null;
      await draftStore.clear();
      ref.read(myMosqueProvider.notifier).clear();
      state = state.copyWith(isAuthenticated: true);
      profile.onboardingCompleted ? nav.toHome() : nav.toOnboarding();
      return false;
    }

    state = state.copyWith(isAuthenticated: true);
    // Links queued while anonymous / before the session existed (06 §2.3).
    // The pending family invite is resumed by the join page itself.
    unawaited(ref.read(deepLinksServicesProvider).flushPending());
    return true;
  }

  /// Starts the connect-email flow from the current anonymous session.
  ///
  /// - [EmailConnectResult.linked]  -> email was new; linked instantly and the
  ///   user is already authenticated (no OTP step).
  /// - [EmailConnectResult.otpSent] -> email belongs to an existing account;
  ///   a code was sent and the caller must call [linkEmailWithOTP].
  /// - [EmailConnectResult.failed]  -> nothing happened.
  Future<EmailConnectResult> connectEmail({required String email}) async {
    if (state.isLoading) return EmailConnectResult.failed;
    state = state.copyWith(isLoading: true);

    final response = await repo.startEmailAuth(email: email);

    final result = await response.when(
      (otpSent) async {
        if (otpSent) {
          appEvents.send(ShowSuccessMessageEvent(locale.auth_otp_sent));
          return EmailConnectResult.otpSent;
        }
        // Instant link: refresh profile bound to the now-permanent account.
        final stay = await _afterLogin();
        if (!stay && !state.isAuthenticated) return EmailConnectResult.failed;
        appEvents.send(ShowSuccessMessageEvent(locale.auth_link_success));
        return stay ? EmailConnectResult.linked : EmailConnectResult.routed;
      },
      (error) async {
        appEvents.send(ShowErrorEvent(error));
        return EmailConnectResult.failed;
      },
    );

    state = state.copyWith(isLoading: false);
    return result;
  }

  /// Converts the current anonymous session into a permanent account by
  /// verifying the OTP code [token] sent to [email].
  Future<bool> linkEmailWithOTP({
    required String email,
    required String token,
  }) {
    return _runLinking(
      () => repo.verifyEmailOtp(email: email, token: token),
    );
  }

  Future<bool> linkWithGoogle() => _runLinking(repo.signInWithGoogle);

  Future<bool> linkWithApple() => _runLinking(repo.signInWithApple);

  Future<bool> _runLinking(Future<SuccessOrError<void>> Function() action) async {
    if (state.isLoading) return false;
    state = state.copyWith(isLoading: true);

    final response = await action();

    final result = await response.when(
      (_) async {
        // Refresh the profile bound to the (now permanent) account and route
        // by account type (§3.1). `true` = caller may close its page.
        final stay = await _afterLogin();
        if (!stay && !state.isAuthenticated) return false;
        appEvents.send(ShowSuccessMessageEvent(locale.auth_link_success));
        return stay;
      },
      (error) async {
        // Swallow user-initiated cancellations — they are not errors.
        final isCancelled = error is ServerFailure &&
            error.exception.type == ServerExceptionType.cancel;
        if (!isCancelled) {
          appEvents.send(ShowErrorEvent(error));
        }
        return false;
      },
    );

    state = state.copyWith(isLoading: false);
    return result;
  }

  Future<void> getUser() async {
    throw UnimplementedError();
  }

  /// Signs the user out and clears every per-user state. No session is
  /// created: the caller sends the user to Welcome, where picking
  /// "worshipper" starts a fresh anonymous session ([startAsWorshipper]).
  Future<bool> logout() async {
    if (state.isLoading) return false;
    state = state.copyWith(isLoading: true);
    final ok = await _endSession(delete: false);
    state = state.copyWith(isLoading: false);
    return ok;
  }

  /// Permanently deletes the user's account (all owned data is cascade-deleted
  /// server-side) and clears the local session and per-user state. Mirrors
  /// [logout]: the caller sends the user to Welcome.
  ///
  /// Sign in with Apple is revoked first, because it needs the session. A
  /// failed revocation never blocks the deletion: the user is told how to
  /// remove Nour from their Apple Account instead.
  Future<bool> deleteUser() async {
    if (state.isLoading) return false;
    state = state.copyWith(isLoading: true);
    final appleRevoked = await repo.revokeAppleAccess();
    final ok = await _endSession(delete: true);
    if (ok && !appleRevoked) {
      appEvents.send(ShowInfoMessageEvent(ref.read(l10nProvider).profile_delete_apple_manual));
    }
    state = state.copyWith(isLoading: false);
    return ok;
  }
}

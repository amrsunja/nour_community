import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/notifications/notifications_services.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../data/models/premium_status_model.dart';
import '../../data/premium_repo.dart';
import 'premium_state.dart';

/// Global Premium state (docs/v2_premium/03 §7.4).
final premiumProvider = StateNotifierProvider<PremiumPresenter, PremiumState>((ref) {
  return PremiumPresenter(ref: ref, repo: ref.read(premiumRepoProvider));
});

/// THE app-side Premium check (display / soft gates only — the server
/// re-checks everything it stores or computes). Ignores the kill switch so
/// paying users keep access when `premium_enabled` is off.
final isPremiumProvider = Provider<bool>((ref) {
  final s = ref.watch(premiumProvider);
  return s.status.isActiveAt(s.serverNow);
});

/// Purchase entry points (paywalls, banner, "See plans"). Never shown to
/// mosque accounts.
final canSellPremiumProvider = Provider<bool>((ref) {
  final enabled = ref.watch(appConfigProvider.select((c) => c.premiumEnabled));
  final isMosque = ref.watch(profileProvider.select((p) => p.profile?.isMosqueAccount ?? false));
  return enabled && !isMosque;
});

/// Family entry points (hub, "I have a code"). Existing families keep
/// working when the flag is off (owners paid for it).
final familyEnabledProvider = Provider<bool>((ref) {
  final enabled = ref.watch(appConfigProvider.select((c) => c.familyEnabled));
  final isMosque = ref.watch(profileProvider.select((p) => p.profile?.isMosqueAccount ?? false));
  final inFamily = ref.watch(premiumProvider.select((s) => s.status.isInFamily));
  return !isMosque && (enabled || inFamily);
});

class PremiumPresenter extends Presenter<PremiumState> {
  PremiumPresenter({required this.ref, required this.repo}) : super(const PremiumState());

  final Ref ref;
  final PremiumRepo repo;

  static const _staleAfter = Duration(hours: 24);
  static const _trialReminderId = 6000;
  static const _trialReminderLead = Duration(days: 2);

  StreamSubscription<DateTime?>? _realtimeSub;
  StreamSubscription<void>? _storeSub;
  Timer? _expiryTimer;
  Timer? _debounce;
  Timer? _storeDebounce;
  int _generation = 0;

  bool get _isAnonymous => supabaseClient.auth.currentUser?.isAnonymous ?? true;

  /// Called once the Supabase session exists (AuthPresenter._identify and
  /// after every login/link). Idempotent; restarts when the user changed.
  Future<void> start() async {
    final uid = supabaseClient.auth.currentUser?.id;
    if (uid == null) return;
    if (state.userId == uid && _realtimeSub != null) {
      await refresh();
      return;
    }
    if (state.userId != null && state.userId != uid) await reset(logOutStore: false);
    final gen = ++_generation;

    state = state.copyWith(userId: uid, isLoading: true);

    // Offline cache first (display only, ≤ 72 h, never beyond expiry).
    final cached = await repo.readCache();
    if (gen != _generation) return;
    if (cached != null && cached.isUsableAt(DateTime.now().toUtc(), forUserId: uid)) {
      state = state.copyWith(status: cached.toStatus(), fromCache: true);
    }

    await repo.identifyStoreUser(uid);
    if (gen != _generation) return;

    _storeSub?.cancel();
    _storeSub = repo.storeChanges.listen((_) => _onStoreChanged());

    _realtimeSub?.cancel();
    try {
      _realtimeSub = repo.watchEntitlement().listen(
            (_) => _scheduleRefresh(),
            onError: (Object e) => talker.warning('premium realtime: $e'),
          );
    } catch (e) {
      talker.warning('premium realtime unavailable: $e');
    }

    await refresh();
    unawaited(prefetchOffering());
  }

  /// RPC refresh; also asks for a store sync when the server snapshot is
  /// older than 24 h (covers missed renewals webhooks).
  Future<void> refresh({bool allowSync = true}) async {
    final uid = state.userId;
    if (uid == null) return;
    final gen = _generation;
    final res = await repo.getMyStatus();
    if (gen != _generation) return;
    await res.when(
      (status) async {
        _apply(status);
        final synced = status.syncedAt;
        final stale = synced == null || state.serverNow.difference(synced) > _staleAfter;
        // Only linked accounts ever bought anything (R4.3).
        if (allowSync && stale && !_isAnonymous && (status.isPremium || synced != null)) {
          await sync();
        }
      },
      (failure) async {
        // Offline: keep the last known status (cache already applied).
        state = state.copyWith(isLoading: false);
      },
    );
  }

  /// RevenueCat → server snapshot (rate limited server-side to 1 / 30 s).
  Future<PremiumStatusModel?> sync() async {
    if (state.userId == null || _isAnonymous) return null;
    final gen = _generation;
    final res = await repo.sync();
    if (gen != _generation) return null;
    return res.when((status) {
      _apply(status);
      return status;
    }, (_) => null);
  }

  void setActivating(bool value) => state = state.copyWith(isActivating: value);

  Future<void> prefetchOffering({bool force = false}) async {
    if (!repo.isStoreConfigured) {
      state = state.copyWith(offeringFailed: true, offeringLoading: false);
      return;
    }
    if (state.offeringLoading || (state.offering != null && !force)) return;
    state = state.copyWith(offeringLoading: true, offeringFailed: false);
    final res = await repo.getOffering();
    res.when(
      (offering) => state = state.copyWith(offering: offering, offeringLoading: false, offeringFailed: false),
      (_) => state = state.copyWith(offeringLoading: false, offeringFailed: true),
    );
  }

  /// Session ended / account switched: clear everything of the previous user.
  Future<void> reset({bool logOutStore = true}) async {
    _generation++;
    _realtimeSub?.cancel();
    _realtimeSub = null;
    _storeSub?.cancel();
    _storeSub = null;
    _expiryTimer?.cancel();
    _debounce?.cancel();
    _storeDebounce?.cancel();
    state = const PremiumState();
    await repo.clearLocal();
    unawaited(_cancelTrialReminder());
    if (logOutStore) await repo.logOutStoreUser();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => refresh(allowSync: false));
  }

  void _onStoreChanged() {
    // The store info itself is never used as truth: ask the server.
    _storeDebounce?.cancel();
    _storeDebounce = Timer(const Duration(seconds: 1), () => sync());
  }

  void _apply(PremiumStatusModel status) {
    final skew = status.serverNow == null
        ? state.clockSkew
        : status.serverNow!.difference(DateTime.now().toUtc());
    state = state.copyWith(
      status: status,
      isLoading: false,
      fromCache: false,
      serverConfirmed: true,
      clockSkew: skew,
    );

    final uid = state.userId;
    if (uid != null) unawaited(repo.writeCache(status, userId: uid));
    _scheduleExpiryTimer(status);
    unawaited(_syncTrialReminder(status));
  }

  /// Locks the UI exactly at expiry when it's within the next 24 h.
  void _scheduleExpiryTimer(PremiumStatusModel status) {
    _expiryTimer?.cancel();
    final exp = status.expiresAt;
    if (!status.isPremium || exp == null) return;
    final left = exp.difference(state.serverNow);
    if (left.isNegative || left > const Duration(hours: 24)) return;
    _expiryTimer = Timer(left + const Duration(seconds: 2), () => refresh());
  }

  /// Local reminder 2 days before a free trial converts (04 §8).
  Future<void> _syncTrialReminder(PremiumStatusModel status) async {
    try {
      final exp = status.expiresAt;
      if (!status.isTrial || status.willRenew != true || exp == null) {
        await _cancelTrialReminder();
        return;
      }
      final at = exp.subtract(_trialReminderLead).toLocal();
      if (at.isBefore(DateTime.now())) {
        await _cancelTrialReminder();
        return;
      }
      final l10n = ref.read(l10nProvider);
      final services = ref.read(notificationsServicesProvider);
      // Never trigger a permission prompt for this: only schedule when
      // notifications are already allowed.
      await services.initializeIfPermitted();
      if (!services.isInitialized) return;
      await services.removeScheduledNotifications(_trialReminderId);
      await services.scheduleAt(
        id: _trialReminderId,
        title: l10n.premium_trial_reminder_title,
        body: l10n.premium_trial_reminder_body,
        when: tz.TZDateTime.from(at, tz.local),
      );
    } catch (e, st) {
      talker.handle(e, st, 'premium_trial_reminder');
    }
  }

  Future<void> _cancelTrialReminder() async {
    try {
      await ref.read(notificationsServicesProvider).removeScheduledNotifications(_trialReminderId);
    } catch (_) {}
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _storeSub?.cancel();
    _expiryTimer?.cancel();
    _debounce?.cancel();
    _storeDebounce?.cancel();
    super.dispose();
  }
}

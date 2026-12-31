import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/routing/navigation_services.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/core/utils/app_store_name.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:nour/src/features/family/data/family_repo.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import '../../data/datasources/revenuecat_datasource.dart' show StorePurchaseOutcome;
import '../../data/models/paywall_package_model.dart';
import '../../data/models/premium_status_model.dart';
import '../../data/premium_repo.dart';
import '../../domain/premium_features.dart';
import 'premium_provider.dart';

enum PaywallPhase {
  idle,
  purchasing,

  /// Purchase done, waiting for the server (≤ 10 s optimistic).
  activating,

  /// > 15 s without server confirmation: "activation in progress".
  activationDelayed,
  restoring,
}

class PaywallState extends Equatable {
  const PaywallState({this.selectedId, this.phase = PaywallPhase.idle});

  final String? selectedId;
  final PaywallPhase phase;

  bool get isBusy => phase != PaywallPhase.idle;

  PaywallState copyWith({String? selectedId, PaywallPhase? phase}) =>
      PaywallState(selectedId: selectedId ?? this.selectedId, phase: phase ?? this.phase);

  @override
  List<Object?> get props => [selectedId, phase];
}

sealed class PaywallEvent {
  const PaywallEvent();
}

/// Server confirmed Premium → welcome screen (replaces the paywall).
class PaywallConfirmedEvent extends PaywallEvent {
  const PaywallConfirmedEvent({required this.plan, required this.restored});
  final String? plan;
  final bool restored;
}

/// The user is a member of someone's family and picked Family (05 §6.5).
class PaywallLeaveFamilyFirstEvent extends PaywallEvent {
  const PaywallLeaveFamilyFirstEvent({this.ownerName});
  final String? ownerName;
}

final paywallProvider = StateNotifierProvider.autoDispose
    .family<PaywallPresenter, PaywallState, PaywallContext>((ref, ctx) {
  return PaywallPresenter(ref: ref, ctx: ctx, repo: ref.read(premiumRepoProvider));
});

class PaywallPresenter extends EventPresenter<PaywallState, PaywallEvent> {
  PaywallPresenter({required this.ref, required this.ctx, required this.repo})
      : _premium = ref.read(premiumProvider.notifier),
        _analytics = ref.read(analyticsRepoProvider),
        _appEvents = ref.read(appEventProvider),
        super(const PaywallState()) {
    _openedAt = DateTime.now();
  }

  final Ref ref;
  final PaywallContext ctx;
  final PremiumRepo repo;

  late final DateTime _openedAt;
  bool _closedTracked = false;
  bool _confirmed = false;
  Timer? _delayTimer;
  ProviderSubscription<bool>? _premiumSub;

  // Captured up-front: `ref` must not be used once the provider is disposed.
  final PremiumPresenter _premium;
  final AnalyticsRepo _analytics;
  final AppEvents _appEvents;

  void init() {
    final premium = ref.read(premiumProvider);
    _analytics.trackPaywallViewed(context: ctx.value, offeringId: premium.offering?.id);
    if (premium.offering == null) {
      unawaited(_premium.prefetchOffering(force: premium.offeringFailed));
    }
  }

  Future<void> retryOffering() => _premium.prefetchOffering(force: true);

  /// Packages to show: everything, or only Family for an existing Solo
  /// subscriber (upgrade path).
  List<PaywallPackageModel> visiblePackages(PaywallOfferingModel offering, PremiumStatusModel status) {
    final soloOwner = status.source == PremiumSource.own && !status.isFamilyPlan;
    return [
      for (final p in offering.packages)
        if (!soloOwner || p.kind.isFamily)
          if (offering.showFamily || !p.kind.isFamily) p,
    ]..sort((a, b) => _order(a.kind).compareTo(_order(b.kind)));
  }

  static int _order(PaywallPackageKind k) => switch (k) {
        PaywallPackageKind.annual => 0,
        PaywallPackageKind.monthly => 1,
        PaywallPackageKind.familyAnnual => 2,
      };

  PaywallPackageModel? selected(List<PaywallPackageModel> visible, PaywallOfferingModel offering) {
    for (final p in visible) {
      if (p.id == state.selectedId) return p;
    }
    if (ctx == PaywallContext.family) {
      for (final p in visible) {
        if (p.kind.isFamily) return p;
      }
    }
    final d = offering.defaultPackage;
    if (d != null && visible.contains(d)) return d;
    return visible.isEmpty ? null : visible.first;
  }

  void select(PaywallPackageModel package) {
    if (state.isBusy || state.selectedId == package.id) return;
    state = state.copyWith(selectedId: package.id);
    _analytics.trackPaywallPackageSelected(context: ctx.value, package: package.kind.analyticsName);
  }

  /// 03 §7.5. [leaveFamilyConfirmed]: the user accepted "Leave X's family
  /// first" (05 §6.5).
  Future<void> purchase(PaywallPackageModel package, {bool leaveFamilyConfirmed = false}) async {
    if (state.isBusy) return;
    final nav = ref.read(navigationServicesProvider);

    // 1. Anonymous users must link an account first (R4.3). Same uid → the
    //    purchase belongs to the account they keep.
    if (supabaseClient.auth.currentUser?.isAnonymous ?? true) {
      final linked = await nav.pushSignIn(
        reason: package.kind.isFamily ? SignInReason.family : SignInReason.premium,
      );
      if (!linked || (supabaseClient.auth.currentUser?.isAnonymous ?? true)) return;
      await _premium.start();
      if (ref.read(isPremiumProvider) && !package.kind.isFamily) {
        _confirm(restored: true);
        return;
      }
    }

    final status = ref.read(premiumProvider).status;

    // Family while being a member elsewhere → leave first (server safety net in 05 §4.3).
    if (package.kind.isFamily && status.isFamilyMember) {
      if (!leaveFamilyConfirmed) {
        send(PaywallLeaveFamilyFirstEvent(ownerName: status.familyOwnerName));
        return;
      }
      final left = await ref.read(familyRepoProvider).leave();
      final ok = left.when((_) => true, (f) {
        _appEvents.send(ShowErrorEvent(f));
        return false;
      });
      if (!ok) return;
      await _premium.refresh(allowSync: false);
    }

    // 2. Store sheet.
    state = state.copyWith(phase: PaywallPhase.purchasing);
    final isTrial = package.showsTrial;
    _analytics.trackPaywallPurchase(AnalyticsEvents.paywallPurchaseStarted,
        context: ctx.value, package: package.kind.analyticsName, isTrial: isTrial);

    final upgradeFrom = (package.kind.isFamily && status.source == PremiumSource.own && !status.isFamilyPlan)
        ? await repo.activeSoloProductId()
        : null;

    final res = await repo.purchase(package, upgradeFromProductId: upgradeFrom);
    final outcome = res.when((o) => o, (failure) {
      _onPurchaseFailure(failure, package);
      return null;
    });
    if (outcome == null) return;
    if (outcome == StorePurchaseOutcome.cancelled) {
      state = state.copyWith(phase: PaywallPhase.idle);
      _analytics.trackPaywallPurchase(AnalyticsEvents.paywallPurchaseCancelled,
          context: ctx.value, package: package.kind.analyticsName);
      return;
    }

    // 3. Purchased → the SERVER decides (R4.4).
    await _activate(package: package, isTrial: isTrial);
  }

  void _onPurchaseFailure(Failure failure, PaywallPackageModel package) {
    state = state.copyWith(phase: PaywallPhase.idle);
    final key = failure is ServerFailure ? failure.exception.messageKey : null;
    _analytics.trackPaywallPurchase(AnalyticsEvents.paywallPurchaseFailed,
        context: ctx.value, package: package.kind.analyticsName, errorCode: key?.name ?? 'unknown');
    if (key == ApiErrorKey.alreadySubscribed) {
      unawaited(restore());
      return;
    }
    _appEvents.send(ShowErrorEvent(failure));
  }

  Future<void> _activate({PaywallPackageModel? package, bool isTrial = false, bool restored = false}) async {
    state = state.copyWith(phase: PaywallPhase.activating);
    _premium.setActivating(true);

    _premiumSub?.close();
    _premiumSub = ref.listen<bool>(isPremiumProvider, (_, isPremium) {
      if (isPremium && state.phase != PaywallPhase.idle) {
        _onServerConfirmed(package: package, isTrial: isTrial, restored: restored);
      }
    });

    _delayTimer?.cancel();
    _delayTimer = Timer(const Duration(seconds: 15), () {
      if (_confirmed || !mounted) return;
      state = state.copyWith(phase: PaywallPhase.activationDelayed);
      talker.warning('premium_activation_timeout');
      FirebaseCrashlytics.instance.recordError(
        StateError('premium_activation_timeout'),
        null,
        reason: 'premium_activation_timeout',
        fatal: false,
      );
    });

    await _premium.sync();
    for (final delay in const [2, 5, 10]) {
      if (_confirmed || !mounted) return;
      if (ref.read(isPremiumProvider)) {
        _onServerConfirmed(package: package, isTrial: isTrial, restored: restored);
        return;
      }
      await Future<void>.delayed(Duration(seconds: delay == 2 ? 2 : 3));
      if (!mounted) return;
      await _premium.refresh(allowSync: false);
    }
    if (!_confirmed && mounted && ref.read(isPremiumProvider)) {
      _onServerConfirmed(package: package, isTrial: isTrial, restored: restored);
    }
    // Otherwise keep listening (realtime + listener above).
  }

  void _onServerConfirmed({PaywallPackageModel? package, bool isTrial = false, bool restored = false}) {
    if (_confirmed || !mounted) return;
    _premium.setActivating(false);
    if (package != null) {
      _analytics.trackPaywallPurchase(AnalyticsEvents.paywallPurchaseSucceeded,
          context: ctx.value, package: package.kind.analyticsName, isTrial: isTrial);
    }
    _confirm(restored: restored);
  }

  void _confirm({required bool restored}) {
    _confirmed = true;
    _delayTimer?.cancel();
    _premiumSub?.close();
    _closedTracked = true;
    state = state.copyWith(phase: PaywallPhase.idle);
    send(PaywallConfirmedEvent(plan: ref.read(premiumProvider).status.plan, restored: restored));
  }

  /// "Restore purchases" (every paywall + Settings → Subscription).
  Future<void> restore() async {
    if (state.isBusy) return;
    final l10n = ref.read(l10nProvider);
    _analytics.trackPremium(AnalyticsEvents.paywallRestoreTapped);

    if (supabaseClient.auth.currentUser?.isAnonymous ?? true) {
      final linked = await ref.read(navigationServicesProvider).pushSignIn(reason: SignInReason.premium);
      if (!linked) return;
      await _premium.start();
    }

    state = state.copyWith(phase: PaywallPhase.restoring);
    final res = await repo.restore();
    final storeHasEntitlement = res.when((v) => v, (failure) {
      state = state.copyWith(phase: PaywallPhase.idle);
      final key = failure is ServerFailure ? failure.exception.messageKey : null;
      _analytics.trackPaywallRestoreResult(
          key == ApiErrorKey.purchaseOwnedByOtherAccount ? 'other_account' : 'error');
      _appEvents.send(ShowErrorEvent(failure));
      return null;
    });
    if (storeHasEntitlement == null) return;

    await _premium.sync();
    if (!mounted) return;
    if (ref.read(isPremiumProvider)) {
      _analytics.trackPaywallRestoreResult('restored');
      _confirm(restored: true);
      return;
    }
    state = state.copyWith(phase: PaywallPhase.idle);
    _analytics.trackPaywallRestoreResult('none');
    _appEvents.send(ShowInfoMessageEvent(l10n.paywall_restore_none(appStoreName)));
  }

  void trackClosed() {
    if (_closedTracked) return;
    _closedTracked = true;
    _analytics.trackPaywallClosed(
      context: ctx.value,
      secondsVisible: DateTime.now().difference(_openedAt).inSeconds,
    );
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _premiumSub?.close();
    if (!_confirmed && state.phase == PaywallPhase.activating) {
      // The page was closed while activating: keep the global flag honest.
      _premium.setActivating(false);
    }
    trackClosed();
    super.dispose();
  }
}

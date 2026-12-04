import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/core/utils/typedefs.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';

import '../../data/family_repo.dart';
import '../../data/models/family_invite_model.dart';
import '../../data/models/family_overview_model.dart';

/// The 05 §2 UI states.
enum FamilyHubState {
  loading,
  noFamilyFree,
  noFamilySolo,
  ownerActive,
  ownerFull,
  ownerInactive,
  memberActive,
  memberInactive,
}

class FamilyState extends Equatable {
  const FamilyState({
    this.overview,
    this.isLoading = false,
    this.failed = false,
    this.isOffline = false,
    this.busyAction,
    this.lastLoadedAt,
  });

  /// Last loaded overview (kept when a refresh fails → "offline" chip).
  final FamilyOverviewModel? overview;
  final bool isLoading;
  final bool failed;
  final bool isOffline;

  /// Name of the action in flight ('invite', 'leave', …) to disable buttons.
  final String? busyAction;
  final DateTime? lastLoadedAt;

  FamilyState copyWith({
    FamilyOverviewModel? overview,
    bool? isLoading,
    bool? failed,
    bool? isOffline,
    String? busyAction,
    bool clearBusy = false,
    DateTime? lastLoadedAt,
  }) =>
      FamilyState(
        overview: overview ?? this.overview,
        isLoading: isLoading ?? this.isLoading,
        failed: failed ?? this.failed,
        isOffline: isOffline ?? this.isOffline,
        busyAction: clearBusy ? null : (busyAction ?? this.busyAction),
        lastLoadedAt: lastLoadedAt ?? this.lastLoadedAt,
      );

  @override
  List<Object?> get props => [overview, isLoading, failed, isOffline, busyAction, lastLoadedAt];
}

final familyProvider = StateNotifierProvider<FamilyPresenter, FamilyState>((ref) {
  return FamilyPresenter(ref: ref, repo: ref.read(familyRepoProvider));
});

/// Derived hub state (05 §2).
final familyHubStateProvider = Provider<FamilyHubState>((ref) {
  final s = ref.watch(familyProvider);
  final premium = ref.watch(premiumProvider.select((p) => p.status));
  final isPremium = ref.watch(isPremiumProvider);
  final o = s.overview;
  if (o == null) return s.failed ? FamilyHubState.noFamilyFree : FamilyHubState.loading;
  if (!o.inFamily) return isPremium && premium.source.name == 'own' ? FamilyHubState.noFamilySolo : FamilyHubState.noFamilyFree;
  final active = o.group!.isActive;
  if (o.isOwner) {
    if (!active) return FamilyHubState.ownerInactive;
    return o.isFull ? FamilyHubState.ownerFull : FamilyHubState.ownerActive;
  }
  return active ? FamilyHubState.memberActive : FamilyHubState.memberInactive;
});

class FamilyPresenter extends Presenter<FamilyState> {
  FamilyPresenter({required this.ref, required this.repo}) : super(const FamilyState());

  final Ref ref;
  final FamilyRepo repo;

  AppEvents get _events => ref.read(appEventProvider);
  AnalyticsRepo get _analytics => ref.read(analyticsRepoProvider);

  Future<void> load({bool silent = false}) async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: !silent || state.overview == null, failed: false);
    final res = await repo.overview();
    res.when(
      (overview) => state = state.copyWith(
        overview: overview,
        isLoading: false,
        failed: false,
        isOffline: false,
        lastLoadedAt: DateTime.now(),
      ),
      (failure) => state = state.copyWith(
        isLoading: false,
        failed: state.overview == null,
        isOffline: state.overview != null,
      ),
    );
  }

  void clear() => state = const FamilyState();

  /// Runs one action at a time; errors go to the global snackbar.
  /// [onValue] receives the success value (e.g. the created invite).
  Future<bool> _run(
    String action,
    Future<SuccessOrError<Object?>> Function() call, {
    bool reload = true,
    bool refreshPremium = false,
    void Function(Object? value)? onValue,
  }) async {
    if (state.busyAction != null) return false;
    state = state.copyWith(busyAction: action);
    final res = await call();
    final ok = res.when((v) {
      onValue?.call(v);
      return true;
    }, (failure) {
      _events.send(ShowErrorEvent(failure));
      return false;
    });
    state = state.copyWith(clearBusy: true);
    if (ok) {
      if (refreshPremium) unawaited(ref.read(premiumProvider.notifier).refresh(allowSync: false));
      if (reload) await load(silent: true);
    }
    return ok;
  }

  /// Reuses the latest valid pending invite unless [forceNew] (05 §6.3:
  /// reopening the sheet must not burn invites).
  Future<FamilyInviteModel?> invite({bool forceNew = false}) async {
    final existing = state.overview?.latestInvite;
    if (!forceNew && existing != null) return existing;
    FamilyInviteModel? created;
    final ok = await _run('invite', () => repo.createInvite(forceNew: forceNew),
        onValue: (v) => created = v as FamilyInviteModel?);
    if (ok) _analytics.trackFamily(AnalyticsEvents.familyInviteCreated);
    return created;
  }

  Future<bool> revokeInvite(String id) => _run('revoke', () => repo.revokeInvite(id));

  Future<bool> leave() async {
    final ok = await _run('leave', repo.leave, refreshPremium: true);
    if (ok) {
      _analytics.trackFamily(AnalyticsEvents.familyLeft);
      _events.send(ShowInfoMessageEvent(ref.read(l10nProvider).family_left_message));
    }
    return ok;
  }

  Future<bool> removeMember(String userId) async {
    final ok = await _run('remove', () => repo.removeMember(userId));
    if (ok) _analytics.trackFamily(AnalyticsEvents.familyMemberRemoved);
    return ok;
  }

  Future<bool> dissolve() async {
    final ok = await _run('dissolve', repo.dissolve, refreshPremium: true);
    if (ok) _analytics.trackFamily(AnalyticsEvents.familyDissolved);
    return ok;
  }

  Future<bool> rename(String? name) {
    final trimmed = name?.trim();
    return _run('rename', () => repo.rename(trimmed == null || trimmed.isEmpty ? null : trimmed));
  }
}

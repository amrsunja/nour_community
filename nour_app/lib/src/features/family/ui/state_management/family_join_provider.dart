import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/routing/navigation_services.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';

import '../../data/family_repo.dart';
import '../../data/models/family_invite_model.dart';
import '../../domain/family_code.dart';
import '../../domain/pending_family_invite.dart';
import 'family_provider.dart';

enum FamilyJoinStep { enterCode, previewing, preview, joining, joined }

class FamilyJoinState extends Equatable {
  const FamilyJoinState({
    this.step = FamilyJoinStep.enterCode,
    this.code,
    this.preview,
    this.errorKey,
  });

  final FamilyJoinStep step;
  final String? code;
  final FamilyInvitePreviewModel? preview;

  /// Inline error under the code field / preview (no snackbar spam).
  final ApiErrorKey? errorKey;

  FamilyJoinState copyWith({
    FamilyJoinStep? step,
    String? code,
    FamilyInvitePreviewModel? preview,
    ApiErrorKey? errorKey,
    bool clearError = false,
  }) =>
      FamilyJoinState(
        step: step ?? this.step,
        code: code ?? this.code,
        preview: preview ?? this.preview,
        errorKey: clearError ? null : (errorKey ?? this.errorKey),
      );

  @override
  List<Object?> get props => [step, code, preview, errorKey];
}

final familyJoinProvider = StateNotifierProvider.autoDispose<FamilyJoinPresenter, FamilyJoinState>((ref) {
  return FamilyJoinPresenter(ref: ref, repo: ref.read(familyRepoProvider));
});

/// Join flow (05 §6.4): validate locally → linked account required →
/// preview (names only) → explicit Join → celebration → hub. Links never
/// join by themselves (R4.6).
class FamilyJoinPresenter extends Presenter<FamilyJoinState> {
  FamilyJoinPresenter({required this.ref, required this.repo}) : super(const FamilyJoinState());

  final Ref ref;
  final FamilyRepo repo;
  String _entry = 'typed';

  void setEntry(String entry) => _entry = entry;

  ApiErrorKey? _keyOf(Failure f) => f is ServerFailure ? f.exception.messageKey : null;

  /// Validates and previews [raw]. Anonymous sessions keep the code pending
  /// and go through the account link first.
  Future<void> submit(String raw) async {
    final code = FamilyCode.parse(raw);
    if (code == null) {
      state = state.copyWith(errorKey: ApiErrorKey.inviteInvalid, step: FamilyJoinStep.enterCode);
      return;
    }
    ref.read(analyticsRepoProvider).trackFamily(AnalyticsEvents.familyJoinStarted, {'entry': _entry});
    state = state.copyWith(code: code, clearError: true);

    if (supabaseClient.auth.currentUser?.isAnonymous ?? true) {
      final store = ref.read(pendingFamilyInviteProvider);
      await store.save(code);
      final linked = await ref.read(navigationServicesProvider).pushSignIn(reason: SignInReason.family);
      if (!linked || (supabaseClient.auth.currentUser?.isAnonymous ?? true)) return;
      await store.clear();
    }
    await _preview(code);
  }

  Future<void> _preview(String code) async {
    state = state.copyWith(step: FamilyJoinStep.previewing, clearError: true);
    final res = await repo.previewInvite(code);
    if (!mounted) return;
    res.when(
      (preview) {
        ref.read(analyticsRepoProvider).trackFamily(AnalyticsEvents.familyJoinPreviewResult, {'result': 'ok'});
        state = state.copyWith(step: FamilyJoinStep.preview, preview: preview);
      },
      (f) {
        final key = _keyOf(f) ?? ApiErrorKey.familyActionFailed;
        ref.read(analyticsRepoProvider).trackFamily(AnalyticsEvents.familyJoinPreviewResult, {'result': key.name});
        state = state.copyWith(step: FamilyJoinStep.enterCode, errorKey: key);
      },
    );
  }

  Future<bool> join() async {
    final code = state.code;
    if (code == null || state.step == FamilyJoinStep.joining) return false;
    state = state.copyWith(step: FamilyJoinStep.joining, clearError: true);
    final res = await repo.join(code);
    if (!mounted) return false;
    return res.when(
      (overview) {
        ref.read(analyticsRepoProvider).trackFamily(AnalyticsEvents.familyJoinResult, {'result': 'ok'});
        ref.read(familyProvider.notifier).load(silent: true);
        ref.read(premiumProvider.notifier).refresh(allowSync: false);
        state = state.copyWith(step: FamilyJoinStep.joined);
        return true;
      },
      (f) {
        final key = _keyOf(f) ?? ApiErrorKey.familyActionFailed;
        ref.read(analyticsRepoProvider).trackFamily(AnalyticsEvents.familyJoinResult, {'result': key.name});
        state = state.copyWith(step: FamilyJoinStep.preview, errorKey: key);
        return false;
      },
    );
  }

  void editCode() => state = const FamilyJoinState();
}

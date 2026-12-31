import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/onboarding/domain/onboarding_step.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';

import '../../data/onboarding_repo.dart';
import 'onboarding_state.dart';

/// Auto-disposed with the onboarding page: a new session (after logout or
/// account deletion) never inherits the previous user's step.
final onboardingProvider = StateNotifierProvider.autoDispose<OnboardingPresenter, OnboardingState>(
	(ref) => OnboardingPresenter(
		repo: ref.read(onboardingRepoProvider),
		ref: ref,
		appEvents: ref.read(appEventProvider),
	)
);

class OnboardingPresenter extends Presenter<OnboardingState> {
	final OnboardingRepo repo;
	final Ref ref;
	final AppEvents appEvents;

	OnboardingPresenter({
		required this.repo,
		required this.ref,
		required this.appEvents
	}) : super(
		OnboardingState(
      isLoading: false,
    )
	);

  int get step => state.step ?? OnboardingStep.first;

  /// Seeds the local step from the persisted one (resume). Only once: after
  /// that the page is driven by [changePage] / [goToPreviousPage] alone.
  void start(int persistedStep) {
    if (state.step != null) return;
    final step = persistedStep.clamp(OnboardingStep.first, OnboardingStep.last);
    state = state.copyWith(step: _skipDisabled(step, forward: true));
  }

  /// Moves immediately; the step is saved in the background so a slow or
  /// failed request never blocks or rewinds the UI.
  void changePage(int page) {
    final target = _skipDisabled(
      page.clamp(OnboardingStep.first, OnboardingStep.last),
      forward: page >= step,
    );
    if (target == state.step) return;
    state = state.copyWith(step: target);
    ref.read(analyticsRepoProvider).trackOnboardingPage(target);
    unawaited(ref.read(profileProvider.notifier).updateLastOnboardingScreen(target));
  }

  /// Never goes below [OnboardingStep.first]; leaving the PageView (back to
  /// the profile-type screen) is handled by the page itself.
  void goToPreviousPage() => changePage(step - 1);

  /// Steps hidden by a kill switch are skipped in the direction of travel.
  int _skipDisabled(int step, {required bool forward}) {
    if (step == OnboardingStep.mosque && !ref.read(appConfigProvider).mosquesEnabled) {
      return forward ? OnboardingStep.screen6 : OnboardingStep.screen5;
    }
    return step;
  }
}

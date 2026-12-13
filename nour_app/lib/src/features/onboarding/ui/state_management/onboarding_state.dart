import 'package:freezed_annotation/freezed_annotation.dart';

part 'onboarding_state.freezed.dart';

@freezed
abstract class OnboardingState with _$OnboardingState  {
  const factory OnboardingState({
    required bool isLoading,
    /// Current [OnboardingStep], owned by the page (no server round-trip).
    /// `null` until [OnboardingPresenter.start] seeds it from the profile.
    int? step,
  }) = _OnboardingState;
}

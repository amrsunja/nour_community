import 'dart:async';
import 'dart:io';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/enums/gender_type.dart';
import 'package:nour/src/core/utils/enums/level_type.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_state.dart';

import '../../data/profile_repo.dart';


final profileProvider = StateNotifierProvider<ProfilePresenter, ProfileState>((ref) {
  return ProfilePresenter(
    repo: ref.read(profileRepoProvider),
    appEvents: ref.read(appEventProvider),
    locale: ref.read(l10nProvider),
  );
});

class ProfilePresenter extends Presenter<ProfileState> {
  final ProfileRepo repo;
  final AppEvents appEvents;
  final AppLocale locale;

  ProfilePresenter({
    required this.repo,
    required this.appEvents,
    required this.locale,
  }) : super(ProfileState(
      isLoading: false,
      profile: null
    ));

  StreamSubscription<dynamic>? _profileSub;

  Future<bool> initProfile() async {
    final response = await repo.getProfile();

    return response.when(
      (s) async {
        state = state.copyWith(profile: s);
        return true;
      },
      (error) {
        appEvents.send(ShowErrorEvent(error));
        return false;
      }
    );
  }

  /// Subscribes to the live profile row so `current_streak` / `earned_ajr_count`
  /// reflect Supabase updates the instant a trigger writes them (idempotent —
  /// safe to call more than once). The last good state is preserved on error.
  void subscribeRealtime() {
    _profileSub?.cancel();
    _profileSub = repo.watchProfile().listen(
      (profile) => state = state.copyWith(profile: profile),
      onError: (Object e) => talker.error('profile realtime: $e'),
    );
    // Keep the server's notion of the user's local day in sync with the device
    // (server derives the day from this offset — see fn_local_date). Fire-and-
    // forget; never blocks the realtime subscription.
    repo.reportTimezoneOffset();
  }

  /// Drops the signed-out / deleted user's profile and its realtime stream
  /// so nothing downstream (guards, onboarding) reads a stale profile.
  void clear() {
    _profileSub?.cancel();
    _profileSub = null;
    state = ProfileState(isLoading: false);
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    super.dispose();
  }

  /// Uploads [file] as the user's new avatar. Toggles [AvatarStatus.uploading]
  /// so the UI can show progress, then writes the returned URL onto the live
  /// profile (Realtime will echo the same change). Returns true on success.
  Future<bool> uploadAvatar(File file) async {
    state = state.copyWith(avatarStatus: AvatarStatus.uploading);
    final response = await repo.uploadAvatar(file);

    return response.when(
      (url) {
        final profile = state.profile;
        state = state.copyWith(
          avatarStatus: AvatarStatus.idle,
          profile: profile?.copyWith(avatar: url),
        );
        return true;
      },
      (error) {
        state = state.copyWith(avatarStatus: AvatarStatus.idle);
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Removes the user's avatar from storage and clears it on the profile.
  Future<bool> deleteAvatar() async {
    state = state.copyWith(avatarStatus: AvatarStatus.deleting);
    final response = await repo.deleteAvatar();

    return response.when(
      (_) {
        final profile = state.profile;
        state = state.copyWith(
          avatarStatus: AvatarStatus.idle,
          profile: profile?.copyWith(clearAvatar: true),
        );
        return true;
      },
      (error) {
        state = state.copyWith(avatarStatus: AvatarStatus.idle);
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Persists [minutes] of daily practice to the user's Supabase profile.
  /// Returns true on success so the caller can decide what to do next.
  Future<bool> updateDailyPracticeTime(int minutes) async {
    state = state.copyWith(isLoading: true);
    final response = await repo.updateDailyPracticeTime(minutes);

    return response.when(
      (_) {
        state = state.copyWith(isLoading: false, profile: state.profile?.copyWith(dailyPracticeTime: minutes));
        return true;
      },
      (error) {
        state = state.copyWith(isLoading: false);
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Persists the chosen [level] to the user's Supabase profile.
  /// Returns true on success so the caller can advance the page.
  Future<bool> updateLevel(LevelType level) async {
    state = state.copyWith(isLoading: true);
    final response = await repo.updateLevel(level);

    return response.when(
      (_) {
        state = state.copyWith(isLoading: false, profile: state.profile?.copyWith(level: level));
        return true;
      },
      (error) {
        state = state.copyWith(isLoading: false);
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Persists the user's display [name] to the Supabase profile.
  Future<bool> updateName(String name) async {
    state = state.copyWith(isLoading: true);
    final response = await repo.updateName(name);

    return response.when(
      (_) {
        state = state.copyWith(isLoading: false, profile: state.profile?.copyWith(name: name));
        return true;
      },
      (error) {
        state = state.copyWith(isLoading: false);
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Saves [name] only when the profile has none yet. Runs in the background
  /// of a sign in, so a failure is logged, never shown.
  Future<void> fillMissingName(String name) async {
    final profile = state.profile;
    if (profile == null || (profile.name?.trim().isNotEmpty ?? false)) return;
    final response = await repo.updateName(name);

    response.when(
      (_) => state = state.copyWith(profile: state.profile?.copyWith(name: name)),
      (error) => talker.warning('fillMissingName failed: $error'),
    );
  }

  /// Persists the user's [gender] to the Supabase profile.
  Future<bool> updateGender(GenderType gender) async {
    state = state.copyWith(isLoading: true);
    final response = await repo.updateGender(gender);

    return response.when(
      (_) {
        state = state.copyWith(isLoading: false, profile: state.profile?.copyWith(gender: gender));
        return true;
      },
      (error) {
        state = state.copyWith(isLoading: false);
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Persists the last onboarding [page] index so users can resume later.
  ///
  /// The onboarding page moves on its own local step (no round-trip), so
  /// this neither toggles [ProfileState.isLoading] nor shows an error toast:
  /// a failed save only means the user resumes one step earlier.
  Future<bool> updateLastOnboardingScreen(int page) async {
    final response = await repo.updateLastOnboardingScreen(page);

    return response.when(
      (_) {
        state = state.copyWith(profile: state.profile?.copyWith(lastOnboardingScreen: page));
        return true;
      },
      (error) {
        talker.warning('updateLastOnboardingScreen($page) failed: $error');
        return false;
      },
    );
  }

  /// Flags the user's onboarding as completed in the Supabase profile.
  Future<bool> markOnboardingCompleted() async {
    state = state.copyWith(isLoading: true);
    final response = await repo.markOnboardingCompleted();

    return response.when(
      (_) {
        state = state.copyWith(isLoading: false, profile: state.profile?.copyWith(onboardingCompleted: true));
        return true;
      },
      (error) {
        state = state.copyWith(isLoading: false);
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Mirrors the server-side `fn_mark_onboarding_paywall_shown` locally.
  void setOnboardingPaywallShown(DateTime at) {
    final p = state.profile;
    if (p == null) return;
    state = state.copyWith(profile: p.copyWith(onboardingPaywallShownAt: at));
  }
}

import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/features/settings/ui/state_management/settings_provider.dart';

import '../../data/premium_repo.dart';
import 'premium_provider.dart';

/// The Premium reciter a free user picked (during onboarding) without
/// unlocking it yet — "choose now, unlock at the end".
///
/// * Saved locally only; the favourite reciter stays a FREE one meanwhile.
/// * Applied as the favourite as soon as the SERVER confirms Premium
///   ([isPremiumProvider]), whichever paywall the purchase came from.
/// * Kept if the user declines, so later upsells can mention their pick.
///
/// UX only: it grants nothing. Playback and the gate still go through
/// [isPremiumProvider] (soft gate, 04 §5.3).
final reciterWishProvider = StateNotifierProvider<ReciterWishPresenter, ReciterType?>((ref) {
  final presenter = ReciterWishPresenter(ref: ref, repo: ref.read(premiumRepoProvider));
  ref.listen<bool>(isPremiumProvider, (_, isPremium) {
    if (isPremium) unawaited(presenter.applyIfUnlocked());
  });
  return presenter;
});

class ReciterWishPresenter extends Presenter<ReciterType?> {
  ReciterWishPresenter({required this.ref, required this.repo}) : super(null) {
    unawaited(_load());
  }

  final Ref ref;
  final PremiumRepo repo;
  bool _touched = false;

  Future<void> _load() async {
    final name = await repo.readReciterWish();
    if (!mounted || _touched) return;
    state = ReciterType.values.where((r) => r.name == name).firstOrNull;
    await applyIfUnlocked();
  }

  Future<void> set(ReciterType reciter) async {
    _touched = true;
    state = reciter;
    await repo.writeReciterWish(reciter.name);
  }

  Future<void> clear() async {
    _touched = true;
    state = null;
    await repo.writeReciterWish(null);
  }

  /// Server-confirmed Premium → the wish becomes the favourite reciter.
  Future<bool> applyIfUnlocked() async {
    final wish = state;
    if (wish == null || !ref.read(isPremiumProvider)) return false;
    final ok = await ref.read(settingsProvider.notifier).selectFavoriteReciter(wish);
    if (ok && mounted && state == wish) await clear();
    return ok;
  }
}

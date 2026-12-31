import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';
import 'package:nour/src/features/settings/ui/state_management/settings_provider.dart';

import '../../data/premium_repo.dart';
import '../../domain/premium_features.dart';
import '../widgets/premium_gate.dart';
import 'premium_provider.dart';

/// Reciters outside `app_config.free_reciters` are Premium (decision O4).
/// SOFT gate (04 §5.3): the audio is on a public CDN — this is UX, not
/// protection, and we don't pretend otherwise.
extension ReciterPremium on ReciterType {
  bool isPremiumFor(List<String> freeReciters) => !freeReciters.contains(name);
}

/// Free reciters. While Premium is not sold (`premium_enabled = false`, the
/// state of every 2.0.x user until launch) EVERY reciter stays free: nothing
/// that was free in 2.0.1 gets locked by the kill switch.
final freeRecitersProvider = Provider<List<String>>((ref) {
  if (!ref.watch(canSellPremiumProvider)) return [for (final r in ReciterType.values) r.name];
  return ref.watch(appConfigProvider.select((c) => c.freeReciters));
});

/// Default FREE reciter used for the fallback (Alafasy unless removed).
final fallbackReciterProvider = Provider<ReciterType>((ref) {
  final free = ref.watch(freeRecitersProvider);
  if (free.contains(ReciterType.defaultReciter.name)) return ReciterType.defaultReciter;
  for (final r in ReciterType.values) {
    if (free.contains(r.name)) return r;
  }
  return ReciterType.defaultReciter;
});

/// The saved favorite (kept even when locked, so it comes back on resubscribe).
final favoriteReciterProvider = Provider<ReciterType>(
  (ref) => ref.watch(settingsProvider.select((s) => s.data?.favoriteReciter)) ?? ReciterType.defaultReciter,
);

/// The favorite is Premium and the user isn't (any more).
final favoriteReciterLockedProvider = Provider<bool>((ref) {
  final fav = ref.watch(favoriteReciterProvider);
  return fav.isPremiumFor(ref.watch(freeRecitersProvider)) && !ref.watch(isPremiumProvider);
});

/// What playback actually uses (04 §5.4): the favorite, or the free fallback.
/// Computed when a track starts — a playing track is never interrupted.
final playbackReciterProvider = Provider<ReciterType>((ref) {
  return ref.watch(favoriteReciterLockedProvider)
      ? ref.watch(fallbackReciterProvider)
      : ref.watch(favoriteReciterProvider);
});

/// One-time info sheet: "`reciter` is a Premium reciter. Playing with
/// `fallback` instead." + "See Premium". Once per favorite reciter.
Future<void> maybeShowReciterFallbackNotice(BuildContext context, WidgetRef ref) async {
  if (!ref.read(favoriteReciterLockedProvider)) return;
  final fav = ref.read(favoriteReciterProvider);
  final fallback = ref.read(fallbackReciterProvider);
  final repo = ref.read(premiumRepoProvider);
  final key = 'reciter_fallback:${fav.name}';
  if (await repo.wasNoticeShown(key)) return;
  await repo.markNoticeShown(key);
  if (!context.mounted) return;

  final l10n = ref.read(l10nProvider);
  final canSell = ref.read(canSellPremiumProvider);
  await UIBottomSheet.show<void>(
    context: context,
    builder: (ctx) {
      final typo = UITheme.of(ctx).typo;
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.premium_reciter_fallback(fav.displayName, fallback.displayName),
                textAlign: TextAlign.center,
                style: typo.inter.title.copyWith(color: UIColorsToken.white),
              ),
              const UISpace.vert(20),
              if (canSell)
                UIButton.primary(
                  label: l10n.premium_see_premium,
                  fullWidth: true,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    ref.read(premiumGateProvider).run(context, PremiumFeature.premiumReciter, onAllowed: () {});
                  },
                ),
              UIButton.textual(label: l10n.premium_got_it, fullWidth: true, onTap: () => Navigator.of(ctx).pop()),
            ],
          ),
        ),
      );
    },
  );
}

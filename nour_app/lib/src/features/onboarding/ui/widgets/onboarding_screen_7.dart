import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/audio/audio_player_provider.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';
import 'package:nour/src/features/onboarding/ui/state_management/onboarding_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_access_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_wish_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_widgets.dart';
import 'package:nour/src/features/settings/ui/state_management/settings_provider.dart';
import 'package:nour/src/features/onboarding/domain/onboarding_step.dart';

import 'premium_reciter_pick_sheet.dart';

class OnboardingScreen7 extends HookConsumerWidget {
  const OnboardingScreen7({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = UITheme.of(context);
    final l10n = ref.watch(l10nProvider);
    final onboarding = ref.read(onboardingProvider.notifier);
    final settingsPresenter = ref.read(settingsProvider.notifier);
    final audioPresenter = ref.read(audioPlayerProvider.notifier);
    final audioState = ref.watch(audioPlayerProvider);

    final stored = ref.watch(
      settingsProvider.select((s) => s.data?.favoriteReciter),
    );
    final isLoading = ref.watch(
      settingsProvider.select((s) => s.isLoading),
    );

    final wish = ref.watch(reciterWishProvider);
    final freeReciters = ref.watch(freeRecitersProvider);
    final isPremium = ref.watch(isPremiumProvider);
    final selected = useState<ReciterType>(wish ?? stored ?? ReciterType.defaultReciter);

    // The wish loads asynchronously (resume after the app was killed).
    useEffect(() {
      if (wish != null) selected.value = wish;
      return null;
    }, [wish]);

    bool isLocked(ReciterType r) => r.isPremiumFor(freeReciters) && !isPremium;

    // "Choose now, unlock at the end": a Premium reciter can be picked here
    // without leaving the onboarding. The purchase is offered on the
    // end-of-onboarding paywall, which mentions this pick.
    Future<void> onSelect(ReciterType reciter) async {
      if (!isLocked(reciter)) {
        selected.value = reciter;
        return;
      }
      final keep = await PremiumReciterPickSheet.show(context, reciter);
      if (keep) selected.value = reciter;
    }

    Future<void> onContinue() async {
      await audioPresenter.stop();
      final pick = selected.value;
      final wishPresenter = ref.read(reciterWishProvider.notifier);
      final bool ok;
      if (isLocked(pick)) {
        // Keep the pick aside; the favourite stays free until the server
        // confirms Premium (then reciterWishProvider applies it).
        await wishPresenter.set(pick);
        final current = stored;
        ok = await settingsPresenter.selectFavoriteReciter(
          current != null && !isLocked(current) ? current : ref.read(fallbackReciterProvider),
        );
      } else {
        await wishPresenter.clear();
        ok = await settingsPresenter.selectFavoriteReciter(pick);
      }
      if (ok) onboarding.changePage(OnboardingStep.screen8);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kPageHorzPadding),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  UISpace.vert(80),
                  UIAppearAnimation(
                    delay: const Duration(milliseconds: 100),
                    child: Text(
                      l10n.onboarding_screen_7_title,
                      textAlign: TextAlign.center,
                      style: theme.typo.inter.largeTitle.copyWith(
                        color: UIColorsToken.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  UIAppearAnimation(
                    delay: const Duration(milliseconds: 220),
                    child: Text(
                      l10n.onboarding_screen_7_description,
                      textAlign: TextAlign.center,
                      style: theme.typo.inter.bodyLarge.copyWith(
                        color: UIColorsToken.textParagraph,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  for (var i = 0; i < ReciterType.values.length; i++)
                    Builder(builder: (_) {
                      final reciter = ReciterType.values[i];
                      final previewUrl =
                          QuranTool.getReciterPreviewUrl(reciter);
                      final isCurrent = audioState.isCurrent(previewUrl);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: UIAppearAnimation(
                          delay: Duration(milliseconds: 320 + i * 70),
                          offsetY: 18,
                          child: _ReciterCard(
                            reciter: reciter,
                            selected: selected.value == reciter,
                            isPremium: reciter.isPremiumFor(freeReciters),
                            isPlaying: isCurrent && audioState.isPlaying,
                            isLoadingPreview: isCurrent && audioState.isLoading,
                            onTap: () => onSelect(reciter),
                            onPreviewTap: () => audioPresenter.toggle(
                              url: previewUrl,
                              title: reciter.displayName,
                              artist: l10n.onboarding_screen_7_reciter_artist,
                              id: 'reciter-preview-${reciter.dbValue}',
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
          UIAppearAnimation(
            delay: const Duration(milliseconds: 900),
            offsetY: 16,
            child: UIButton.primary(
              label: l10n.common_continue,
              fullWidth: true,
              isBusy: isLoading,
              onTap: onContinue,
            ),
          ),
          const UISpace.vert(10),
        ],
      ),
    );
  }
}

class _ReciterCard extends StatelessWidget {
  const _ReciterCard({
    required this.reciter,
    required this.selected,
    this.isPremium = false,
    required this.isPlaying,
    required this.isLoadingPreview,
    required this.onTap,
    required this.onPreviewTap,
  });

  final ReciterType reciter;
  final bool selected;
  /// Shows the Premium chip (a preview stays free for everyone).
  final bool isPremium;
  final bool isPlaying;
  final bool isLoadingPreview;
  final VoidCallback onTap;
  final VoidCallback onPreviewTap;

  @override
  Widget build(BuildContext context) {
    final theme = UITheme.of(context);
    final accent = UIColorsToken.textYellow;
    final iconColor = (isPlaying) ? accent : UIColorsToken.white;

    return UITap(
      onTap: onTap,
      child: UIGradientCard(
        selected: selected,
        child: Row(
          children: [
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: theme.typo.inter.title.copyWith(
                  color: selected ? accent : UIColorsToken.white,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
                child: Text(reciter.displayName),
              ),
            ),
            if (isPremium) ...[
              const PremiumBadge(),
              const UISpace.horz(10),
            ],
            if (isLoadingPreview)
              UICircularProgressBar(size: 22)
            else
              UIIcon(
                UIIconsToken.icons.volume,
                color: iconColor,
                size: 22,
                onTap: onPreviewTap,
              ),
          ],
        ),
      ),
    );
  }
}

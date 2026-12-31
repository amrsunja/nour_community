import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';
import 'package:nour/src/features/quran/ui/widgets/quran_star_badge_widget.dart';

import '../state_management/quran_player_provider.dart';
import 'quran_player_progress_widgets.dart';

/// Shared Hero tag: the surah name flies from the mini-player into the
/// title of the full-screen player (and back on close).
const kQuranSurahNameHeroTag = 'quran-player-surah-name';

const double _kMiniRadius = 16;

/// Tap target of the mini-player transport buttons.
const double _kMiniButton = 38;

/// Hero flight of the surah name: both texts are scaled to the flying rect
/// and cross-faded, so the smaller mini-player style grows smoothly into the
/// player title (and shrinks back on close).
Widget quranSurahNameHeroShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext fromContext,
  BuildContext toContext,
) {
  final from = (fromContext.widget as Hero).child;
  final to = (toContext.widget as Hero).child;
  // The route animation runs 0 → 1 on push and 1 → 0 on pop: 1 is always
  // the full-screen player side.
  final player = direction == HeroFlightDirection.push ? to : from;
  final mini = direction == HeroFlightDirection.push ? from : to;

  Widget scaled(Widget child) =>
      FittedBox(fit: BoxFit.contain, alignment: AlignmentDirectional.centerStart, child: child);

  return Material(
    type: MaterialType.transparency,
    child: AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(animation.value.clamp(0.0, 1.0));
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(opacity: 1 - t, child: scaled(mini)),
            Opacity(opacity: t, child: scaled(player)),
          ],
        );
      },
    ),
  );
}

/// Mini-player shown above the nav bar on every tab while a Quran listening
/// session exists. Tap: full-screen player. Close button or swipe down:
/// stop and close.
class QuranMiniPlayerWidget extends ConsumerWidget {
  const QuranMiniPlayerWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isActive = ref.watch(quranPlayerProvider.select((s) => s.isActive));

    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: !isActive
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, kQuranMiniPlayerGap),
              child: Dismissible(
                key: const ValueKey('quran-mini-player'),
                direction: DismissDirection.down,
                onDismissed: (_) => ref.read(quranPlayerProvider.notifier).dismiss(),
                child: UITap(
                  onTap: () => ref.read(navigationServicesProvider).toQuranPlayer(),
                  child: const _MiniPlayerCard(),
                ),
              ),
            ),
    );
  }
}

class _MiniPlayerCard extends ConsumerWidget {
  const _MiniPlayerCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo;
    final l10n = ref.watch(l10nProvider);
    final langCode = Localizations.localeOf(context).languageCode;
    final presenter = ref.read(quranPlayerProvider.notifier);
    final surahNumber = ref.watch(quranPlayerProvider.select((s) => s.surahNumber));
    final reciter = ref.watch(quranPlayerProvider.select((s) => s.reciter));
    final surah = QuranTool.getSurah(surahNumber);

    return Material(
      color: UIColorsToken.bgSecondaryGreen,
      borderRadius: BorderRadius.circular(_kMiniRadius),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: kQuranMiniPlayerHeight,
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 0, 4, 0),
                child: Row(
                  children: [
                    QuranStarBadgeWidget(number: surahNumber, size: 36),
                    const UISpace.horz(10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Hero(
                                  tag: kQuranSurahNameHeroTag,
                                  flightShuttleBuilder: quranSurahNameHeroShuttle,
                                  child: Text(
                                    QuranTool.localizedSurahName(surah, langCode),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: typo.inter.headline.copyWith(
                                      color: UIColorsToken.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const _MiniAyahCounter(),
                            ],
                          ),
                          const UISpace.vert(1),
                          Text(
                            reciter.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph),
                          ),
                        ],
                      ),
                    ),
                    const _MiniPlayPauseButton(),
                    // Stops playback; the position is kept for the next play.
                    _MiniIconButton(
                      icon: Icons.close_rounded,
                      label: l10n.quran_player_close,
                      size: 22,
                      onTap: presenter.dismiss,
                    ),
                  ],
                ),
              ),
            ),
            Consumer(
              builder: (context, ref, _) => QuranSmoothProgressLine(
                value: ref.watch(quranPlayerProvider.select((s) => s.surahProgress)),
                height: 3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// " - 2 / 286" after the surah name: the current ayah a bit bigger than the
/// total. Hidden while the basmala plays.
class _MiniAyahCounter extends ConsumerWidget {
  const _MiniAyahCounter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo;
    final ayah = ref.watch(quranPlayerProvider.select((s) => s.ayahNumber));
    final total = ref.watch(quranPlayerProvider.select((s) => s.versesCount));
    if (ayah <= 0) return const SizedBox.shrink();

    final muted = typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: ' - ', style: muted),
          TextSpan(
            text: '$ayah',
            style: typo.inter.headline.copyWith(color: UIColorsToken.textYellow, fontWeight: FontWeight.w700),
          ),
          TextSpan(text: ' / $total', style: muted.copyWith(fontSize: 11)),
        ],
      ),
      maxLines: 1,
      // "2 / 286" reads left to right in every locale.
      textDirection: TextDirection.ltr,
    );
  }
}

class _MiniPlayPauseButton extends ConsumerWidget {
  const _MiniPlayPauseButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final presenter = ref.read(quranPlayerProvider.notifier);
    final isPlaying = ref.watch(quranPlayerProvider.select((s) => s.isPlaying));
    final isLoading = ref.watch(quranPlayerProvider.select((s) => s.isLoading));
    final hasError = ref.watch(quranPlayerProvider.select((s) => s.hasError));

    if (isLoading && !hasError) {
      return const SizedBox(
        width: _kMiniButton,
        height: _kMiniButton,
        child: Center(child: UICircularProgressBar(size: 18, color: UIColorsToken.white)),
      );
    }
    return _MiniIconButton(
      icon: hasError
          ? Icons.refresh_rounded
          : isPlaying
          ? Icons.pause_rounded
          : Icons.play_arrow_rounded,
      label: hasError
          ? l10n.quran_try_again
          : isPlaying
          ? l10n.quran_player_pause
          : l10n.quran_player_play,
      size: 30,
      onTap: hasError ? presenter.retry : presenter.togglePlay,
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({required this.icon, required this.label, required this.onTap, this.size = 26});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: UITap(
        onTap: onTap,
        child: SizedBox(
          width: _kMiniButton,
          height: _kMiniButton,
          child: Icon(icon, size: size, color: UIColorsToken.white),
        ),
      ),
    );
  }
}

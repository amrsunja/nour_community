import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/fonts.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';
import 'package:nour/src/features/dua_wall/ui/widgets/dua_wall_widgets.dart' show DuaWallBackground;

import '../state_management/quran_player_provider.dart';
import '../widgets/quran_ayah_carousel_widget.dart';
import '../widgets/quran_edge_fade_widget.dart';
import '../widgets/quran_mini_player_widget.dart';
import '../widgets/quran_player_progress_widgets.dart';
import '../widgets/quran_player_sheets.dart';

/// Full-screen Quran player: the ayah being recited in the middle (smooth
/// transition on every ayah), surah dropdown at the top, swipe sideways to
/// change surah, reciter, seek bar, transport controls and volume. Opened
/// from the mini-player with a Hero animation.
@RoutePage()
class QuranPlayerPage extends ConsumerWidget {
  const QuranPlayerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const Positioned.fill(child: DuaWallBackground(child: SizedBox.expand())),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: kPageHorzPadding),
              child: Column(
                children: [
                  _TopBar(onClose: () => context.router.maybePop()),
                  const Expanded(child: _AyahStage()),
                  const UISpace.vert(12),
                  const QuranAyahCarouselWidget(),
                  const _Controls(),
                  const UISpace.vert(20),
                  const _ReciterChip(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo;
    final l10n = ref.watch(l10nProvider);
    final langCode = Localizations.localeOf(context).languageCode;
    final surahNumber = ref.watch(quranPlayerProvider.select((s) => s.surahNumber));
    final surah = QuranTool.getSurah(surahNumber);
    final titleStyle = typo.inter.title.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600);

    return SizedBox(
      height: 56,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: l10n.quran_player_close,
            child: UITap(
              onTap: onClose,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.keyboard_arrow_down_rounded, size: 32, color: UIColorsToken.white),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Semantics(
                button: true,
                label: l10n.quran_player_choose_surah,
                child: UITap(
                  onTap: () => showQuranSurahPickerSheet(context),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                    decoration: BoxDecoration(
                      color: UIColorsToken.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: UIColorsToken.yellow.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: Text('$surahNumber. ', key: ValueKey(surahNumber), style: titleStyle),
                        ),
                        // Only the name is the Hero: it matches the mini-player
                        // text exactly. One Hero outside the switcher, so a
                        // surah change never shows two heroes with this tag.
                        Flexible(
                          child: Hero(
                            tag: kQuranSurahNameHeroTag,
                            flightShuttleBuilder: quranSurahNameHeroShuttle,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: Text(
                                QuranTool.localizedSurahName(surah, langCode),
                                key: ValueKey(surahNumber),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: titleStyle,
                              ),
                            ),
                          ),
                        ),
                        const UISpace.horz(4),
                        const Icon(Icons.keyboard_arrow_down_rounded, color: UIColorsToken.textYellow, size: 22),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// The ayah being recited. Swipe sideways to change surah (reading
/// direction aware).
class _AyahStage extends ConsumerWidget {
  const _AyahStage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo;
    final l10n = ref.watch(l10nProvider);
    final langCode = Localizations.localeOf(context).languageCode;
    final presenter = ref.read(quranPlayerProvider.notifier);
    final surahNumber = ref.watch(quranPlayerProvider.select((s) => s.surahNumber));
    final ayahNumber = ref.watch(quranPlayerProvider.select((s) => s.ayahNumber));
    final surah = QuranTool.getSurah(surahNumber);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    final isBasmala = ayahNumber == 0;
    final arabic = isBasmala ? QuranTool.basmala : QuranTool.getVerse(surahNumber, ayahNumber).text;
    final showTranslation = langCode != 'ar';
    final translation = showTranslation
        ? QuranTool.getVerseTranslation(isBasmala ? 1 : surahNumber, isBasmala ? 1 : ayahNumber, langCode: langCode)
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 250) return;
        // Swipe towards the start of the reading direction = next surah.
        final towardsStart = rtl ? v > 0 : v < 0;
        towardsStart ? presenter.nextSurah() : presenter.previousSurah();
      },
      child: Column(
        children: [
          const UISpace.vert(8),
          Text(
            surah.nameArabic,
            textDirection: TextDirection.rtl,
            style: typo.inter.hero.copyWith(fontFamily: FontFamily.amiriQuran, color: UIColorsToken.textYellow),
          ),
          const UISpace.vert(4),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 550),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(animation),
                  child: child,
                ),
              ),
              child: _AyahText(key: ValueKey('$surahNumber:$ayahNumber'), arabic: arabic, translation: translation),
            ),
          ),
          const UISpace.vert(4),
        ],
      ),
    );
  }
}

class _AyahText extends StatelessWidget {
  const _AyahText({super.key, required this.arabic, this.translation});

  final String arabic;
  final String? translation;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    // Long ayahs get a smaller size; very long ones scroll.
    final len = arabic.length;
    final fontSize = len < 80
        ? 30.0
        : len < 200
        ? 26.0
        : len < 400
        ? 22.0
        : 20.0;

    // Scrolled text fades out at the top and bottom instead of being cut;
    // the padding keeps text at rest clear of the faded bands.
    return QuranEdgeFadeWidget(
      fadeExtent: _kTextFade,
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: _kTextFade),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight - _kTextFade * 2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  arabic,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: typo.inter.bodyLarge.copyWith(
                    fontFamily: FontFamily.amiriQuran,
                    fontSize: fontSize,
                    color: UIColorsToken.white,
                    height: 2.1,
                  ),
                ),
                if (translation != null && translation!.isNotEmpty) ...[
                  const UISpace.vert(16),
                  Text(
                    translation!,
                    textAlign: TextAlign.center,
                    style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const double _kTextFade = 28;

class _ReciterChip extends ConsumerWidget {
  const _ReciterChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo;
    final l10n = ref.watch(l10nProvider);
    final reciter = ref.watch(quranPlayerProvider.select((s) => s.reciter));

    return Semantics(
      button: true,
      label: l10n.quran_player_choose_reciter,
      child: UITap(
        onTap: () => showQuranReciterPickerSheet(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: UIColorsToken.bgSecondaryGreen, borderRadius: BorderRadius.circular(100)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.mic_none_rounded, size: 18, color: UIColorsToken.textYellow),
              const UISpace.horz(8),
              Flexible(
                child: Text(
                  reciter.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.white),
                ),
              ),
              const UISpace.horz(4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: UIColorsToken.textParagraph),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeekBar extends ConsumerWidget {
  const _SeekBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(quranPlayerProvider.select((s) => s.surahProgress));
    final ayah = ref.watch(quranPlayerProvider.select((s) => s.ayahNumber));
    final total = ref.watch(quranPlayerProvider.select((s) => s.versesCount));
    return QuranPlayerSeekBar(
      progress: progress,
      ayahNumber: ayah,
      versesCount: total,
      onSeekToAyah: ref.read(quranPlayerProvider.notifier).seekToAyah,
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final presenter = ref.read(quranPlayerProvider.notifier);
    final isPlaying = ref.watch(quranPlayerProvider.select((s) => s.isPlaying));
    final isLoading = ref.watch(quranPlayerProvider.select((s) => s.isLoading));
    final hasError = ref.watch(quranPlayerProvider.select((s) => s.hasError));

    // Transport controls stay left-to-right in every locale.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _RoundIconButton(
            icon: Icons.skip_previous_rounded,
            label: l10n.quran_player_previous_ayah,
            onTap: presenter.previousAyah,
          ),
          const UISpace.horz(28),
          Semantics(
            button: true,
            label: hasError
                ? l10n.quran_try_again
                : isPlaying
                ? l10n.quran_player_pause
                : l10n.quran_player_play,
            child: UITap(
              onTap: hasError ? presenter.retry : presenter.togglePlay,
              child: _PlayProgressRing(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: UIColorsToken.black,
                    boxShadow: UIShadowToken.kMd,
                  ),
                  child: Center(
                    child: isLoading && !hasError
                        ? const UICircularProgressBar(size: 28, color: UIColorsToken.white)
                        : Icon(
                            hasError
                                ? Icons.refresh_rounded
                                : isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 44,
                            color: UIColorsToken.white,
                          ),
                  ),
                ),
              ),
            ),
          ),
          const UISpace.horz(28),
          _RoundIconButton(
            icon: Icons.skip_next_rounded,
            label: l10n.quran_player_next_ayah,
            onTap: presenter.nextAyah,
          ),
        ],
      ),
    );
  }
}

/// Surah progress around the play button. Watches the progress on its own
/// so position updates don't rebuild the whole transport row.
class _PlayProgressRing extends ConsumerWidget {
  const _PlayProgressRing({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(quranPlayerProvider.select((s) => s.surahProgress));
    return QuranProgressRing(value: progress, child: child);
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: UITap(
        onTap: onTap,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(shape: BoxShape.circle, color: UIColorsToken.white.withValues(alpha: 0.06)),
          child: Icon(icon, size: 32, color: UIColorsToken.white),
        ),
      ),
    );
  }
}

class _VolumeSlider extends ConsumerWidget {
  const _VolumeSlider();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final volume = ref.watch(quranPlayerProvider.select((s) => s.volume));
    final presenter = ref.read(quranPlayerProvider.notifier);

    return Row(
      children: [
        Icon(Icons.volume_mute_rounded, size: 22, color: UIColorsToken.textParagraph),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: UIColorsToken.yellow,
              inactiveTrackColor: UIColorsToken.white.withValues(alpha: 0.2),
              thumbColor: UIColorsToken.textYellow,
              overlayColor: UIColorsToken.yellow.withValues(alpha: 0.15),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(
              value: volume,
              semanticFormatterCallback: (v) => '${l10n.quran_player_volume} ${(v * 100).round()}%',
              onChanged: presenter.setVolume,
            ),
          ),
        ),
        Icon(Icons.volume_up_rounded, size: 22, color: UIColorsToken.textParagraph),
      ],
    );
  }
}

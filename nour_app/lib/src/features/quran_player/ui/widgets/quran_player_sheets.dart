import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/fonts.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_access_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_wish_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_gate.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_widgets.dart';
import 'package:nour/src/features/quran/ui/widgets/quran_star_badge_widget.dart';
import 'package:nour/src/features/settings/ui/state_management/settings_provider.dart';

import '../state_management/quran_player_provider.dart';

/// All 114 surahs. Picking one closes the sheet and plays it.
Future<void> showQuranSurahPickerSheet(BuildContext context) {
  return UIBottomSheet.show<void>(context: context, useRootNavigator: true, builder: (_) => const _SurahPickerSheet());
}

class _SurahPickerSheet extends ConsumerStatefulWidget {
  const _SurahPickerSheet();

  @override
  ConsumerState<_SurahPickerSheet> createState() => _SurahPickerSheetState();
}

class _SurahPickerSheetState extends ConsumerState<_SurahPickerSheet> {
  static const _rowExtent = 68.0;
  late final ScrollController _scroll;
  final _surahs = QuranTool.getAllSurahs();

  @override
  void initState() {
    super.initState();
    final current = ref.read(quranPlayerProvider).surahNumber;
    // Open on the current surah, a couple of rows below the top.
    _scroll = ScrollController(initialScrollOffset: ((current - 3) * _rowExtent).clamp(0, double.infinity));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    final l10n = ref.watch(l10nProvider);
    final langCode = Localizations.localeOf(context).languageCode;
    final current = ref.watch(quranPlayerProvider.select((s) => s.surahNumber));

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              l10n.quran_player_choose_surah,
              style: typo.inter.title.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              itemExtent: _rowExtent,
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 12),
              itemCount: _surahs.length,
              itemBuilder: (context, i) {
                final surah = _surahs[i];
                final selected = surah.number == current;
                return UITap(
                  onTap: () {
                    Navigator.of(context).pop();
                    final presenter = ref.read(quranPlayerProvider.notifier);
                    unawaited(
                      presenter.playSurah(surah.number, fromAyah: (surah.number == 1 || surah.number == 9) ? 1 : 0),
                    );
                  },
                  child: Container(
                    color: selected ? UIColorsToken.yellow.withValues(alpha: 0.1) : Colors.transparent,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        QuranStarBadgeWidget(number: surah.number, size: 44),
                        const UISpace.horz(12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                QuranTool.localizedSurahName(surah, langCode),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: typo.inter.title.copyWith(
                                  color: selected ? UIColorsToken.textYellow : UIColorsToken.white,
                                ),
                              ),
                              Text(
                                '${surah.versesCount} ${l10n.quran_verses}',
                                style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          surah.nameArabic,
                          textDirection: TextDirection.rtl,
                          style: typo.inter.title.copyWith(
                            fontFamily: FontFamily.amiriQuran,
                            color: selected ? UIColorsToken.textYellow : UIColorsToken.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Reciter choice. Same rules as Settings › Favourite reciter: it updates the
/// favourite (the player switches voice on the same ayah), and Premium
/// reciters go through the Premium gate. Listening itself stays free.
Future<void> showQuranReciterPickerSheet(BuildContext context) {
  return UIBottomSheet.show<void>(
    context: context,
    useRootNavigator: true,
    builder: (_) => const _ReciterPickerSheet(),
  );
}

class _ReciterPickerSheet extends ConsumerWidget {
  const _ReciterPickerSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo;
    final l10n = ref.watch(l10nProvider);
    final playing = ref.watch(quranPlayerProvider.select((s) => s.reciter));
    final freeReciters = ref.watch(freeRecitersProvider);
    final wish = ref.watch(reciterWishProvider);

    Future<void> onSelect(ReciterType reciter) async {
      final navigator = Navigator.of(context);
      if (wish != null && wish != reciter) {
        unawaited(ref.read(reciterWishProvider.notifier).clear());
      }
      Future<void> apply() async {
        if (navigator.canPop()) navigator.pop();
        await ref.read(settingsProvider.notifier).selectFavoriteReciter(reciter);
      }

      if (!reciter.isPremiumFor(freeReciters)) return apply();
      await ref.read(premiumGateProvider).run(context, PremiumFeature.premiumReciter, onAllowed: apply);
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.quran_player_choose_reciter,
              style: typo.inter.title.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600),
            ),
            const UISpace.vert(12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: ReciterType.values.length,
                separatorBuilder: (_, _) => const UISpace.vert(8),
                itemBuilder: (context, i) {
                  final reciter = ReciterType.values[i];
                  final selected = reciter == playing;
                  return UITap(
                    onTap: () => onSelect(reciter),
                    child: UIGradientCard(
                      selected: selected,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              reciter.displayName,
                              style: typo.inter.title.copyWith(
                                color: selected ? UIColorsToken.textYellow : UIColorsToken.white,
                                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (reciter.isPremiumFor(freeReciters)) ...[
                            PremiumBadge(label: reciter == wish ? l10n.reciter_your_pick : null),
                            const UISpace.horz(8),
                          ],
                          if (selected) const Icon(Icons.graphic_eq_rounded, color: UIColorsToken.textYellow, size: 22),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

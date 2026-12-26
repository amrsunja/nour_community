import 'package:flutter/material.dart';
import 'package:nour/gen/fonts.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';

import 'quran_star_badge_widget.dart';

/// A single surah row in the "All Surahs" list: a star badge holding the
/// surah number, the English name + verse count / revelation place, and the
/// Arabic name on the trailing edge.
class QuranSurahCardWidget extends StatelessWidget {
  const QuranSurahCardWidget({
    super.key,
    required this.surah,
    this.highlighted = false,
    this.onTap,
    this.onPlay,
    this.isPlaying = false,
  });

  final SurahInfo surah;

  /// Subtle highlight for the surah that matches the current reading position.
  final bool highlighted;

  final VoidCallback? onTap;

  /// Starts the Quran player on this surah (no button when null).
  final VoidCallback? onPlay;

  /// This surah is the one the Quran player is reciting right now.
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    final l10n = AppLocale.of(context);
    final langCode = Localizations.localeOf(context).languageCode;
    final place = surah.isMakki ? l10n.quran_meccan : l10n.quran_medinan;

    return UIGradientCard(
      onTap: onTap,
      selected: highlighted,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          QuranStarBadgeWidget(number: surah.number),
          const UISpace.horz(14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  QuranTool.localizedSurahName(surah, langCode),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typo.inter.title.copyWith(color: UIColorsToken.white),
                ),
                const UISpace.vert(4),
                Text(
                  '${surah.versesCount} ${l10n.quran_verses}  |  $place',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typo.inter.bodySmall.copyWith(
                    color: UIColorsToken.yellow.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          const UISpace.horz(12),
          Text(
            surah.nameArabic,
            textDirection: TextDirection.rtl,
            style: typo.inter.title.copyWith(
              fontFamily: FontFamily.amiriQuran,
              color: UIColorsToken.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (onPlay != null) ...[
            const UISpace.horz(12),
            QuranPlayButtonWidget(isPlaying: isPlaying, onTap: onPlay!),
          ],
        ],
      ),
    );
  }
}

/// Small round gold play button used to start the Quran player from a list.
class QuranPlayButtonWidget extends StatelessWidget {
  const QuranPlayButtonWidget({
    super.key,
    required this.onTap,
    this.isPlaying = false,
    this.size = 34,
  });

  final VoidCallback onTap;
  final bool isPlaying;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    return Semantics(
      button: true,
      label: isPlaying ? l10n.quran_player_now_playing : l10n.quran_player_play,
      child: UITap(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: UIColorsToken.bgPriYellow,
            boxShadow: UIShadowToken.kMd,
          ),
          child: Icon(
            isPlaying ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
            size: size * 0.6,
            color: UIColorsToken.white,
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/app_vibrations.dart';

/// What the user picked in [QuizPickerSheet].
enum QuizPick { daily, universes }

/// Dashboard "Quiz" quick action: lets the user choose between the Daily quiz
/// and the Universes (Quiz History). Both count for the streak. Returns the
/// choice; the caller navigates once the sheet is closed.
abstract final class QuizPickerSheet {
  static Future<QuizPick?> show(BuildContext context) {
    return UIBottomSheet.show<QuizPick>(
      context: context,
      // Root navigator: the sheet covers the home nav bar.
      useRootNavigator: true,
      builder: (_) => const _QuizPickerBody(),
    );
  }
}

class _QuizPickerBody extends StatelessWidget {
  const _QuizPickerBody();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    final typo = UITheme.of(context).typo.inter;

    void pick(QuizPick p) {
      AppVibrations.buttonClick();
      Navigator.of(context).pop(p);
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.quiz_picker_title,
              textAlign: TextAlign.center,
              style: typo.largeTitle.copyWith(color: UIColorsToken.white),
            ).animate().fadeIn(duration: 300.ms).moveY(begin: 8, end: 0, curve: Curves.easeOutCubic),
            const UISpace.vert(6),
            Text(
              l10n.quiz_picker_subtitle,
              textAlign: TextAlign.center,
              style: typo.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
            ).animate().fadeIn(delay: 80.ms, duration: 300.ms),
            const UISpace.vert(24),
            UIFeatureCard(
              title: l10n.tools_daily_quiz,
              subtitle: l10n.quiz_picker_daily_subtitle,
              badge: '+10',
              colors: const [Color(0xff2C3427), Color(0xff1B2118)],
              art: UIFloatingArt(
                child: UIGlowingBlock(
                  shadow: UIShadowToken.texts,
                  child: Assets.images.illustration14.image(height: 64, filterQuality: FilterQuality.high),
                ),
              ),
              onTap: () => pick(QuizPick.daily),
            ).animate().fadeIn(delay: 140.ms, duration: 380.ms).moveY(begin: 24, end: 0, curve: Curves.easeOutCubic),
            const UISpace.vert(14),
            UIFeatureCard(
              title: l10n.qh_universes_title,
              subtitle: l10n.quiz_picker_universes_subtitle,
              colors: const [Color(0xff1E2A2E), Color(0xff121815)],
              starry: true,
              art: const UIFloatingArt(
                delay: Duration(milliseconds: 700),
                child: UIUniverseIcon(size: 60, color: UIColorsToken.textYellow),
              ),
              onTap: () => pick(QuizPick.universes),
            ).animate().fadeIn(delay: 240.ms, duration: 380.ms).moveY(begin: 24, end: 0, curve: Curves.easeOutCubic),
            const UISpace.vert(16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.local_fire_department_rounded, size: 16, color: UIColorsToken.textYellow),
                const UISpace.horz(6),
                Flexible(
                  child: Text(
                    l10n.quiz_picker_streak_hint,
                    textAlign: TextAlign.center,
                    style: typo.bodySmall.copyWith(color: UIColorsToken.textParagraph),
                  ),
                ),
              ],
            ).animate().fadeIn(delay: 380.ms, duration: 400.ms),
          ],
        ),
      ),
    );
  }
}

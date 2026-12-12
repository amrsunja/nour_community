import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:nour/gen/fonts.gen.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/audio/app_sound.dart';
import 'package:nour/src/core/audio/audio_player_provider.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/audio/sound_effect_provider.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/features/quiz/ui/widgets/quiz_option_tile.dart';
import 'package:nour/src/features/quiz/ui/widgets/quiz_result_toast.dart';
import 'package:nour/src/features/quiz/ui/widgets/quiz_reward_badge.dart';
import 'package:nour/src/features/quiz/ui/widgets/quiz_reward_view.dart';

import '../../data/models/quiz_history_models.dart';
import '../state_management/quiz_history_game_provider.dart';
import '../widgets/quiz_history_widgets.dart';

/// A Quiz History level, laid out like the daily quiz (QuizPage): sunrise
/// backdrop, step dots, "Question x/y", the question and options A–D,
/// Validate → correction toast → Continue, then the level reward screen.
///
/// Pops with the [QhFinishResult] (null when left before the end) so the map
/// refreshes and parts the clouds.
@RoutePage()
class QuizHistoryGamePage extends ConsumerWidget {
  const QuizHistoryGamePage({super.key, required this.attempt});

  final QhAttempt attempt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final state = ref.watch(qhGameProvider(attempt));
    final lang = Localizations.localeOf(context).languageCode;

    // `pop`, not `maybePop`: maybePop goes back through the PopScope below,
    // which can't pop and calls close() again, so the page never left.
    void leave([QhFinishResult? result]) {
      unawaited(ref.read(audioPlayerProvider.notifier).pause());
      context.router.pop(result);
    }

    Future<void> close() async {
      if (state.result != null) {
        leave(state.result);
        return;
      }
      final ok = await _confirmLeave(context, l10n);
      if (ok && context.mounted) leave();
    }

    final level = state.attempt.level;
    final levelTitle = level.title.of(lang);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(close());
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        switchInCurve: Curves.easeOutCubic,
        child: state.result != null
            ? _LevelReward(
                key: const ValueKey('result'),
                result: state.result!,
                l10n: l10n,
                onDone: () => leave(state.result),
              )
            : UIGradientLinedScaffold(
                key: const ValueKey('playing'),
                bgArabicText: level.chapterTitle.values['ar'] ?? 'اختبار',
                appBar: _GameAppBar(
                  title: levelTitle.isEmpty ? l10n.qh_level(level.number) : levelTitle,
                  closeLabel: l10n.common_close,
                  onClose: close,
                ),
                body: _Playing(attempt: attempt, state: state, l10n: l10n, lang: lang),
              ),
      ),
    );
  }

  static Future<bool> _confirmLeave(BuildContext context, AppLocale l10n) async {
    final res = await UIBottomSheet.show<bool>(
      context: context,
      builder: (ctx) {
        final typo = UITheme.of(ctx).typo.inter;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.qh_quit_title,
                  textAlign: TextAlign.center,
                  style: typo.largeTitle.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.qh_quit_body,
                  textAlign: TextAlign.center,
                  style: typo.body.copyWith(color: UIColorsToken.textParagraph),
                ),
                const SizedBox(height: 22),
                UIButton.primary(
                  label: l10n.qh_quit_cancel,
                  fullWidth: true,
                  onTap: () => Navigator.of(ctx).pop(false),
                ),
                const SizedBox(height: 10),
                UIButton.secondary(
                  label: l10n.qh_quit_confirm,
                  fullWidth: true,
                  onTap: () => Navigator.of(ctx).pop(true),
                ),
              ],
            ),
          ),
        );
      },
    );
    return res ?? false;
  }
}

/// UIAppBar with a close cross instead of the back chevron (the level opens
/// from the bottom, over the map).
class _GameAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _GameAppBar({required this.title, required this.closeLabel, required this.onClose});

  final String title;
  final String closeLabel;
  final VoidCallback onClose;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 56,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: typo.inter.title.copyWith(color: UIColorsToken.white),
              ),
            ),
            PositionedDirectional(
              start: 12,
              child: Semantics(
                button: true,
                label: closeLabel,
                child: UIIcon(UIIconsToken.icons.x, color: UIColorsToken.yellow, onTap: onClose),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Playing extends HookConsumerWidget {
  const _Playing({required this.attempt, required this.state, required this.l10n, required this.lang});

  final QhAttempt attempt;
  final QhGameState state;
  final AppLocale l10n;
  final String lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presenter = ref.read(qhGameProvider(attempt).notifier);
    final pageController = usePageController(initialPage: math.max(0, state.index));

    // Keep the PageView in sync with the presenter-driven index.
    ref.listen(qhGameProvider(attempt).select((s) => s.index), (_, next) {
      if (!pageController.hasClients) return;
      unawaited(
        pageController.animateToPage(next, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic),
      );
    });

    if (state.questions.isEmpty) return const Center(child: UICircularProgressBar());

    final typo = UITheme.of(context).typo.inter;
    final q = state.current;
    final answer = q.answer;
    final total = state.questions.length;

    return Column(
      children: [
        const UISpace.vert(8),
        _ProgressDots(total: total, currentIndex: state.index),
        const UISpace.vert(16),
        Text(l10n.qh_question_of(state.index + 1, total), style: typo.title.copyWith(color: UIColorsToken.textYellow)),
        const UISpace.vert(8),
        Expanded(
          child: Stack(
            children: [
              PageView.builder(
                controller: pageController,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: total,
                itemBuilder: (context, i) {
                  final question = state.questions[i];
                  final a = question.answer;
                  return _QuestionView(
                    key: ValueKey(question.id),
                    question: question,
                    l10n: l10n,
                    lang: lang,
                    selected: a?.selected ?? (i == state.index ? state.selected : null),
                    onSelect: a == null && i == state.index ? presenter.select : null,
                  );
                },
              ),
              if (answer != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: kPageHorzPadding),
                    child: QuizResultToast(
                      key: ValueKey('qh_toast_${q.id}'),
                      isCorrect: answer.correct,
                      title: answer.correct ? l10n.quiz_correct_title : l10n.quiz_wrong_title,
                      body: answer.explanation.isEmpty
                          ? (answer.correct ? null : l10n.quiz_good_answer(q.options[answer.correctOption - 1].of(lang)))
                          : answer.explanation.of(lang),
                      ajr: answer.correct ? q.ajr : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: answer != null
              ? UIButton.primary(
                  label: l10n.common_continue,
                  fullWidth: true,
                  isBusy: state.isFinishing,
                  onTap: () {
                    unawaited(ref.read(audioPlayerProvider.notifier).pause());
                    unawaited(presenter.next());
                  },
                )
              : _ValidateButton(
                  enabled: state.selected != null,
                  busy: state.isSubmitting,
                  label: l10n.quiz_validate,
                  onTap: () async {
                    // The server checks the answer; the feedback sound plays
                    // with the toast it reveals.
                    final correct = await presenter.validate();
                    if (correct != null) {
                      unawaited(ref.read(soundEffectServiceProvider).playQuizAnswer(isCorrect: correct));
                    }
                  },
                ),
        ),
      ],
    );
  }
}

/// One question, like the daily quiz QuizQuestionCard: prompt, the Arabic
/// focal block (text + listen + transliteration), then options A–D, all
/// making a soft staggered entrance.
class _QuestionView extends StatelessWidget {
  const _QuestionView({
    super.key,
    required this.question,
    required this.l10n,
    required this.lang,
    required this.selected,
    required this.onSelect,
  });

  final QhQuestion question;
  final AppLocale l10n;
  final String lang;

  /// 1-based picked option, or null.
  final int? selected;
  final ValueChanged<int>? onSelect;

  static const _letters = ['A', 'B', 'C', 'D'];

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    final answer = question.answer;
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      // Room to scroll the last options out from under the toast.
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 140),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            question.prompt.of(lang),
            textAlign: TextAlign.center,
            style: typo.title.copyWith(color: UIColorsToken.white),
          ),
          if (question.arabicText != null) ...[
            const UISpace.vert(20),
            Text(
              question.arabicText!,
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: typo.hero.copyWith(fontFamily: FontFamily.amiriQuran, color: UIColorsToken.white, fontWeight: FontWeight.w600),
            ),
          ],
          if (question.transliteration != null || question.audioUrl != null) ...[
            const UISpace.vert(8),
            _Transliteration(question: question, l10n: l10n),
          ],
          if (!question.promptAfter.isEmpty) ...[
            const UISpace.vert(12),
            Text(question.promptAfter.of(lang), textAlign: TextAlign.center, style: typo.bodyMedium),
          ],
          const UISpace.vert(28),
          for (var i = 0; i < question.options.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == question.options.length - 1 ? 0 : 12),
              child:
                  QuizOptionTile(
                        letter: _letters[i],
                        text: question.options[i].of(lang),
                        selected: selected == i + 1,
                        answered: answer != null,
                        isCorrect: answer?.correctOption == i + 1,
                        onTap: onSelect == null ? null : () => onSelect!(i + 1),
                      )
                      .animate(delay: Duration(milliseconds: 90 * i))
                      .fadeIn(duration: const Duration(milliseconds: 360))
                      .moveY(begin: 16, end: 0, curve: Curves.easeOutCubic),
            ),
        ],
      ),
    );
  }
}

class _Transliteration extends ConsumerWidget {
  const _Transliteration({required this.question, required this.l10n});

  final QhQuestion question;
  final AppLocale l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo.inter;
    final audio = ref.watch(audioPlayerProvider);
    final url = question.audioUrl;
    final playing = url != null && audio.currentUrl == url && audio.isPlaying;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (url != null) ...[
          Semantics(
            button: true,
            label: l10n.qh_listen,
            child: UITap(
              onTap: () => ref
                  .read(audioPlayerProvider.notifier)
                  .toggle(url: url, title: question.arabicText ?? question.transliteration ?? 'Nour'),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: UIColorsToken.bgPriYellow,
                  boxShadow: UIShadowToken.sliderBull,
                ),
                child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 20, color: UIColorsToken.black),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        if (question.transliteration != null)
          Flexible(
            child: Text(
              question.transliteration!,
              textAlign: TextAlign.center,
              style: typo.bodySmall.copyWith(color: UIColorsToken.yellow),
            ),
          ),
      ],
    );
  }
}

/// Step dots of the daily quiz (QuizProgressDots), with connectors that
/// shrink so a 10-question level still fits the width.
class _ProgressDots extends StatelessWidget {
  const _ProgressDots({required this.total, required this.currentIndex});

  final int total;
  final int currentIndex;

  static const _dot = 10.0;
  static const _margin = 4.0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kPageHorzPadding),
      child: LayoutBuilder(
        builder: (context, c) {
          final dots = total * (_dot + _margin * 2);
          final gap = total <= 1 ? 0.0 : ((c.maxWidth - dots) / (total - 1)).clamp(2.0, 35.0);
          return SizedBox(
            height: _dot,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < total; i++) ...[
                  if (i > 0)
                    SizedBox(
                      width: gap,
                      child: Divider(color: UIColorsToken.yellow.withValues(alpha: .5), thickness: 0.4),
                    ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                    margin: const EdgeInsets.symmetric(horizontal: _margin),
                    width: _dot,
                    height: _dot,
                    decoration: BoxDecoration(
                      color: i == currentIndex
                          ? UIColorsToken.textYellow
                          : UIColorsToken.yellow.withValues(alpha: i < currentIndex ? 0.4 : 0.15),
                      borderRadius: BorderRadius.circular(100),
                      boxShadow: i <= currentIndex ? UIShadowToken.sliderBull : null,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Greyed out (and ignores taps) until an option is picked.
class _ValidateButton extends StatelessWidget {
  const _ValidateButton({required this.enabled, required this.busy, required this.label, required this.onTap});

  final bool enabled;
  final bool busy;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.45,
      child: IgnorePointer(
        ignoring: !enabled,
        child: UIButton.primary(label: label, fullWidth: true, isBusy: busy, onTap: onTap),
      ),
    );
  }
}

/// End of the level, staged like the daily quiz reward (QuizRewardView): the
/// medallion pops in a breathing halo under twinkling stars, the level stars
/// drop in one by one, then the verdict, the score / ajr and the CTA.
class _LevelReward extends HookConsumerWidget {
  const _LevelReward({super.key, required this.result, required this.l10n, required this.onDone});

  final QhFinishResult result;
  final AppLocale l10n;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo.inter;
    final passed = result.passed;

    useEffect(() {
      if (passed) {
        unawaited(
          ref.read(soundEffectServiceProvider).play(result.chapterCompleted ? AppSound.achievement3 : AppSound.achievement2),
        );
      }
      return null;
    }, const []);

    // Small phones: the hero shrinks instead of pushing the CTA off screen.
    final heroSize = math.min(240.0, MediaQuery.sizeOf(context).height * 0.26);

    Widget staged(Widget child, int delayMs, {double dy = 16}) => child
        .animate(delay: Duration(milliseconds: delayMs))
        .fadeIn(duration: const Duration(milliseconds: 480))
        .moveY(begin: dy, end: 0, curve: Curves.easeOutCubic);

    return UIGradientLinedScaffold(
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          children: [
            const Spacer(flex: 3),
            SizedBox.square(
              dimension: heroSize,
              child: FittedBox(
                child: UiRepeatingStarsAnimation(
                  child: QuizRewardHalo(
                    child: passed
                        ? const QuizRewardBadge(size: 220)
                              .animate()
                              .scaleXY(
                                begin: 0.5,
                                end: 1,
                                duration: const Duration(milliseconds: 850),
                                curve: Curves.elasticOut,
                              )
                              .fadeIn(duration: const Duration(milliseconds: 450))
                        : const SizedBox.square(dimension: 220, child: Center(child: QhStarsRow(stars: 0, size: 52))),
                  ),
                ),
              ),
            ),
            if (passed) ...[const SizedBox(height: 4), QhStarsRow(stars: result.stars, size: 36)],
            const SizedBox(height: 20),
            staged(
              Text(
                result.chapterCompleted && passed
                    ? l10n.qh_chapter_completed
                    : passed
                    ? l10n.qh_result_passed_title
                    : l10n.qh_result_failed_title,
                textAlign: TextAlign.center,
                style: typo.display.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w700),
              ),
              300,
              dy: 18,
            ),
            const SizedBox(height: 10),
            staged(
              Text(
                passed
                    ? l10n.qh_result_correct(result.correctCount, result.total)
                    : l10n.qh_result_failed_body(result.passAjr),
                textAlign: TextAlign.center,
                maxLines: 3,
                style: typo.bodyLarge.copyWith(color: UIColorsToken.textParagraph),
              ),
              450,
              dy: 14,
            ),
            const SizedBox(height: 22),
            staged(
              Row(
                children: [
                  Expanded(
                    child: QuizRewardStatBox(value: '${result.earnedAjr}/${result.maxAjr}', label: l10n.qh_result_score),
                  ),
                  const UISpace.horz(12),
                  Expanded(
                    child: QuizRewardStatBox(
                      value: '+${result.awardedAjr}',
                      label: l10n.qh_result_ajr_label,
                      highlight: true,
                    ),
                  ),
                ],
              ),
              720,
            ),
            if (result.awardedAjr == 0 && result.earnedAjr > 0) ...[
              const SizedBox(height: 12),
              staged(
                Text(
                  l10n.qh_result_no_new_ajr,
                  textAlign: TextAlign.center,
                  style: typo.caption.copyWith(color: UIColorsToken.textParagraph),
                ),
                800,
                dy: 8,
              ),
            ],
            const Spacer(flex: 4),
            staged(
              UIButton.primary(label: passed ? l10n.common_continue : l10n.qh_back_to_map, fullWidth: true, onTap: onDone),
              900,
              dy: 20,
            ),
          ],
        ),
      ),
    );
  }
}

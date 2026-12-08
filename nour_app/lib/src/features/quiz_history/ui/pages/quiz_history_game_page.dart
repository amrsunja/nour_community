import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/audio/audio_player_provider.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/audio/sound_effect_provider.dart';
import 'package:nour/src/features/quiz/ui/widgets/quiz_option_tile.dart';
import 'package:nour/src/features/quiz/ui/widgets/quiz_result_toast.dart';

import '../../data/models/quiz_history_models.dart';
import '../state_management/quiz_history_game_provider.dart';
import '../widgets/quiz_history_widgets.dart';

/// A Quiz History level (Figma 2608-27754): close, gold progress, energy;
/// the question (Arabic text + audio + transliteration), options A–D,
/// Validate → correction → Continue, then the level result in place.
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
    final presenter = ref.read(qhGameProvider(attempt).notifier);
    final lang = Localizations.localeOf(context).languageCode;

    Future<void> close() async {
      if (state.result != null) {
        await context.router.maybePop(state.result);
        return;
      }
      final leave = await _confirmLeave(context, l10n);
      if (leave && context.mounted) await context.router.maybePop();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(close());
      },
      child: Scaffold(
        backgroundColor: UIColorsToken.bgPrimary,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: _GameBackground()),
            SafeArea(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                child: state.result != null
                    ? _ResultView(
                        key: const ValueKey('result'),
                        result: state.result!,
                        l10n: l10n,
                        onDone: () => context.router.maybePop(state.result),
                      )
                    : _Playing(
                        key: const ValueKey('playing'),
                        state: state,
                        presenter: presenter,
                        l10n: l10n,
                        lang: lang,
                        onClose: close,
                      ),
              ),
            ),
          ],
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
                  style: typo.body.copyWith(color: UIColorsToken.white.withValues(alpha: 0.7)),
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

class _GameBackground extends StatelessWidget {
  const _GameBackground();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff45513F), Color(0xff2B3326), UIColorsToken.bgPrimary],
          stops: [0, 0.3, 0.65],
        ),
      ),
      child: SizedBox.expand(),
    );
  }
}

class _Playing extends ConsumerWidget {
  const _Playing({
    super.key,
    required this.state,
    required this.presenter,
    required this.l10n,
    required this.lang,
    required this.onClose,
  });

  final QhGameState state;
  final QhGamePresenter presenter;
  final AppLocale l10n;
  final String lang;
  final VoidCallback onClose;

  static const _letters = ['A', 'B', 'C', 'D'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typo = UITheme.of(context).typo.inter;
    if (state.questions.isEmpty) return const Center(child: UICircularProgressBar());

    final q = state.current;
    final answer = q.answer;
    final total = state.questions.length;
    final energy = state.attempt.energy;

    return Column(
      children: [
        // Top bar: close, progress, energy.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              QhRoundButton(icon: Icons.close_rounded, onTap: onClose, semanticLabel: l10n.common_close),
              const SizedBox(width: 12),
              Expanded(child: _GoldProgress(value: total == 0 ? 0 : state.answeredCount / total)),
              if (energy != null) ...[const SizedBox(width: 12), QhEnergyPill(energy: energy, compact: true)],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          l10n.qh_question_of(state.index + 1, total),
          style: typo.title.copyWith(color: UIColorsToken.textYellow),
        ),
        Expanded(
          child: Stack(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a),
                    child: child,
                  ),
                ),
                child: SingleChildScrollView(
                  key: ValueKey(q.id),
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 140),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        q.prompt.of(lang),
                        textAlign: TextAlign.center,
                        style: typo.title.copyWith(color: UIColorsToken.white),
                      ),
                      if (q.arabicText != null) ...[
                        const SizedBox(height: 18),
                        Text(
                          q.arabicText!,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: typo.hero.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w600),
                        ),
                      ],
                      if (q.transliteration != null || q.audioUrl != null) ...[
                        const SizedBox(height: 10),
                        _Transliteration(question: q, l10n: l10n),
                      ],
                      if (!q.promptAfter.isEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          q.promptAfter.of(lang),
                          textAlign: TextAlign.center,
                          style: typo.title.copyWith(color: UIColorsToken.white),
                        ),
                      ],
                      const SizedBox(height: 24),
                      for (var i = 0; i < q.options.length; i++) ...[
                        QuizOptionTile(
                          letter: _letters[i],
                          text: q.options[i].of(lang),
                          selected: (answer?.selected ?? state.selected) == i + 1,
                          answered: answer != null,
                          isCorrect: answer?.correctOption == i + 1,
                          onTap: answer == null ? () => presenter.select(i + 1) : null,
                        ).animate(delay: (60 * i).ms).fadeIn(duration: 260.ms).slideY(begin: 0.15, end: 0),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
              if (answer != null)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 10,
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
                    ref.read(audioPlayerProvider.notifier).pause();
                    presenter.next();
                  },
                )
              : QhGoldButton(
                  label: l10n.quiz_validate,
                  enabled: state.selected != null,
                  busy: state.isSubmitting,
                  onTap: () async {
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
                width: 34,
                height: 34,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: UIColorsToken.yellow),
                child: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 22,
                  color: UIColorsToken.black,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        if (question.transliteration != null)
          Flexible(
            child: Text(
              question.transliteration!,
              style: typo.body.copyWith(
                color: UIColorsToken.textYellow,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
      ],
    );
  }
}

class _GoldProgress extends StatelessWidget {
  const _GoldProgress({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 12,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(100),
      ),
      alignment: AlignmentDirectional.centerStart,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(100),
              gradient: const LinearGradient(colors: [Color(0xFFC59F54), Color(0xFFF2D68D)]),
              boxShadow: const [BoxShadow(color: Color(0x80C59F54), blurRadius: 8)],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({super.key, required this.result, required this.l10n, required this.onDone});

  final QhFinishResult result;
  final AppLocale l10n;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    final passed = result.passed;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        children: [
          const Spacer(),
          QhStarsRow(stars: result.stars),
          const SizedBox(height: 24),
          Text(
            result.chapterCompleted && passed
                ? l10n.qh_chapter_completed
                : passed
                ? l10n.qh_result_passed_title
                : l10n.qh_result_failed_title,
            textAlign: TextAlign.center,
            style: typo.largeTitle.copyWith(color: UIColorsToken.white, fontWeight: FontWeight.w700),
          ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.2, end: 0),
          const SizedBox(height: 8),
          Text(
            passed ? l10n.qh_result_correct(result.correctCount, result.total) : l10n.qh_result_failed_body(result.passAjr),
            textAlign: TextAlign.center,
            style: typo.body.copyWith(color: UIColorsToken.white.withValues(alpha: 0.7)),
          ).animate().fadeIn(delay: 300.ms),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: _Stat(label: l10n.qh_result_score, value: '${result.earnedAjr}/${result.maxAjr}'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Stat(
                  label: l10n.qh_result_ajr_label,
                  value: '+${result.awardedAjr}',
                  highlight: result.awardedAjr > 0,
                ),
              ),
            ],
          ).animate().fadeIn(delay: 450.ms).slideY(begin: 0.2, end: 0),
          if (result.awardedAjr == 0 && result.earnedAjr > 0) ...[
            const SizedBox(height: 12),
            Text(
              l10n.qh_result_no_new_ajr,
              textAlign: TextAlign.center,
              style: typo.caption.copyWith(color: UIColorsToken.white.withValues(alpha: 0.6)),
            ),
          ],
          const Spacer(flex: 2),
          QhGoldButton(
            label: passed ? l10n.common_continue : l10n.qh_back_to_map,
            onTap: onDone,
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo.inter;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFF463B24) : UIColorsToken.bgSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: highlight ? UIColorsToken.textYellow : QhColors.panelBorder),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: typo.largeTitle.copyWith(color: UIColorsToken.textYellow, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(label, style: typo.caption.copyWith(color: UIColorsToken.white.withValues(alpha: 0.7))),
        ],
      ),
    );
  }
}

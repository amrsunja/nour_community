import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../data/models/quiz_history_models.dart';
import '../../data/quiz_history_repo.dart';

class QhGameState extends Equatable {
  const QhGameState({
    required this.attempt,
    required this.questions,
    required this.index,
    this.selected,
    this.isSubmitting = false,
    this.isFinishing = false,
    this.earnedAjr = 0,
    this.correctCount = 0,
    this.result,
    this.finishFailed = false,
  });

  final QhAttempt attempt;

  /// Questions of the attempt; answered ones carry their [QhQuestion.answer].
  final List<QhQuestion> questions;
  final int index;

  /// 1-based option picked for the current question (before Validate).
  final int? selected;
  final bool isSubmitting;
  final bool isFinishing;
  final int earnedAjr;
  final int correctCount;
  final QhFinishResult? result;
  final bool finishFailed;

  QhQuestion get current => questions[index.clamp(0, questions.length - 1)];
  bool get currentAnswered => current.answer != null;
  int get answeredCount => questions.where((q) => q.answer != null).length;
  bool get allAnswered => answeredCount >= questions.length;
  bool get canValidate => selected != null && !currentAnswered && !isSubmitting;

  QhGameState copyWith({
    List<QhQuestion>? questions,
    int? index,
    int? selected,
    bool clearSelected = false,
    bool? isSubmitting,
    bool? isFinishing,
    int? earnedAjr,
    int? correctCount,
    QhFinishResult? result,
    bool? finishFailed,
  }) => QhGameState(
    attempt: attempt,
    questions: questions ?? this.questions,
    index: index ?? this.index,
    selected: clearSelected ? null : selected ?? this.selected,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    isFinishing: isFinishing ?? this.isFinishing,
    earnedAjr: earnedAjr ?? this.earnedAjr,
    correctCount: correctCount ?? this.correctCount,
    result: result ?? this.result,
    finishFailed: finishFailed ?? this.finishFailed,
  );

  @override
  List<Object?> get props => [
    attempt,
    questions,
    index,
    selected,
    isSubmitting,
    isFinishing,
    earnedAjr,
    correctCount,
    result,
    finishFailed,
  ];
}

final qhGameProvider = StateNotifierProvider.autoDispose.family<QhGamePresenter, QhGameState, QhAttempt>((
  ref,
  attempt,
) {
  return QhGamePresenter(ref: ref, repo: ref.read(quizHistoryRepoProvider), attempt: attempt);
});

/// One level being played. Answers are checked one by one by the server
/// (fn_qh_answer); the score, stars and ajr come from fn_qh_finish.
class QhGamePresenter extends Presenter<QhGameState> {
  QhGamePresenter({required this.ref, required this.repo, required QhAttempt attempt})
    : super(
        QhGameState(
          attempt: attempt,
          questions: attempt.questions,
          // Resume on the first unanswered question.
          index: attempt.questions.indexWhere((q) => q.answer == null).clamp(0, attempt.questions.length),
          earnedAjr: attempt.earnedAjr,
          correctCount: attempt.correctCount,
        ),
      ) {
    if (attempt.questions.isNotEmpty && state.allAnswered) unawaited(finish());
  }

  final Ref ref;
  final QuizHistoryRepo repo;

  void select(int option) {
    if (state.currentAnswered || state.isSubmitting) return;
    state = state.copyWith(selected: option);
  }

  /// Sends the picked option; returns whether it was right (null on error).
  Future<bool?> validate() async {
    final option = state.selected;
    if (option == null || !state.canValidate) return null;
    final question = state.current;
    state = state.copyWith(isSubmitting: true);
    final res = await repo.answer(attemptId: state.attempt.id, questionId: question.id, option: option);
    if (!mounted) return null;
    return res.when(
      (r) {
        state = state.copyWith(
          isSubmitting: false,
          questions: [for (final q in state.questions) q.id == r.questionId ? q.withAnswer(r.answer) : q],
          earnedAjr: r.earnedAjr,
          correctCount: r.correctCount,
        );
        return r.answer.correct;
      },
      (failure) {
        state = state.copyWith(isSubmitting: false);
        ref.read(appEventProvider).send(ShowErrorEvent(failure));
        return null;
      },
    );
  }

  /// Next question, or the end of the level.
  Future<void> next() async {
    if (!state.currentAnswered) return;
    if (state.allAnswered) return finish();
    final nextIndex = state.questions.indexWhere((q) => q.answer == null);
    state = state.copyWith(index: nextIndex, clearSelected: true);
  }

  Future<void> finish() async {
    if (state.isFinishing || state.result != null) return;
    state = state.copyWith(isFinishing: true, finishFailed: false);
    final res = await repo.finish(state.attempt.id);
    if (!mounted) return;
    res.when(
      (r) {
        state = state.copyWith(isFinishing: false, result: r);
        unawaited(
          ref.read(analyticsRepoProvider).trackQuizHistory(AnalyticsEvents.quizHistoryLevelFinished, {
            'level_id': r.levelId,
            'passed': r.passed,
            'stars': r.stars,
            'correct': r.correctCount,
            'total': r.total,
          }),
        );
      },
      (failure) {
        state = state.copyWith(isFinishing: false, finishFailed: true);
        ref.read(appEventProvider).send(ShowErrorEvent(failure));
      },
    );
  }
}

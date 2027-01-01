import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import 'datasources/quiz_history_remote_datasource.dart';
import 'models/quiz_history_models.dart';

final quizHistoryRepoProvider = Provider(
  (ref) => QuizHistoryRepo(remote: ref.read(quizHistoryRemoteDataProvider)),
);

class QuizHistoryRepo {
  QuizHistoryRepo({required this.remote});

  final QuizHistoryRemoteDatasource remote;

  Future<SuccessOrError<List<QhUniverse>>> universes() => Failure.exceptionsCatcher(remote.universes);
  Future<SuccessOrError<QhMap>> map(String universeId) => Failure.exceptionsCatcher(() => remote.map(universeId));
  Future<SuccessOrError<QhEnergy>> energy() => Failure.exceptionsCatcher(remote.energy);
  Future<SuccessOrError<QhAttempt>> startLevel(int levelId) =>
      Failure.exceptionsCatcher(() => remote.startLevel(levelId));
  Future<SuccessOrError<QhAnswerResult>> answer({
    required String attemptId,
    required int questionId,
    required int option,
  }) => Failure.exceptionsCatcher(
    () => remote.answer(attemptId: attemptId, questionId: questionId, option: option),
  );
  Future<SuccessOrError<QhFinishResult>> finish(String attemptId) =>
      Failure.exceptionsCatcher(() => remote.finish(attemptId));
}

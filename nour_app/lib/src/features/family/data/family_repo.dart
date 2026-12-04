import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import 'datasources/family_remote_datasource.dart';
import 'models/family_goal_model.dart';
import 'models/family_invite_model.dart';
import 'models/family_leaderboard_entry_model.dart';
import 'models/family_overview_model.dart';

final familyRepoProvider = Provider((ref) => FamilyRepo(remote: ref.read(familyRemoteDataProvider)));

class FamilyRepo {
  FamilyRepo({required this.remote});

  final FamilyRemoteDatasource remote;

  Future<SuccessOrError<FamilyOverviewModel>> overview() => Failure.exceptionsCatcher(remote.overview);
  Future<SuccessOrError<FamilyInviteModel>> createInvite({bool forceNew = false}) =>
      Failure.exceptionsCatcher(() => remote.createInvite(forceNew: forceNew));
  Future<SuccessOrError<void>> revokeInvite(String id) => Failure.exceptionsCatcher(() => remote.revokeInvite(id));
  Future<SuccessOrError<FamilyInvitePreviewModel>> previewInvite(String code) =>
      Failure.exceptionsCatcher(() => remote.previewInvite(code));
  Future<SuccessOrError<FamilyOverviewModel>> join(String code) => Failure.exceptionsCatcher(() => remote.join(code));
  Future<SuccessOrError<void>> leave() => Failure.exceptionsCatcher(remote.leave);
  Future<SuccessOrError<void>> removeMember(String userId) =>
      Failure.exceptionsCatcher(() => remote.removeMember(userId));
  Future<SuccessOrError<void>> dissolve() => Failure.exceptionsCatcher(remote.dissolve);
  Future<SuccessOrError<void>> rename(String? name) => Failure.exceptionsCatcher(() => remote.rename(name));
  Future<SuccessOrError<List<FamilyLeaderboardEntryModel>>> leaderboard(FamilyLeaderboardPeriod period) =>
      Failure.exceptionsCatcher(() => remote.leaderboard(period));
  Future<SuccessOrError<List<FamilyGoalModel>>> goals({bool includePast = false}) =>
      Failure.exceptionsCatcher(() => remote.goals(includePast: includePast));
  Future<SuccessOrError<List<FamilyGoalTemplateModel>>> goalTemplates() =>
      Failure.exceptionsCatcher(remote.goalTemplates);
  Future<SuccessOrError<FamilyGoalModel?>> createGoal(FamilyGoalKind kind) =>
      Failure.exceptionsCatcher(() => remote.createGoal(kind));
  Future<SuccessOrError<void>> cancelGoal(String goalId) => Failure.exceptionsCatcher(() => remote.cancelGoal(goalId));
}

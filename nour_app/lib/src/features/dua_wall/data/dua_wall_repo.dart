import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import '../domain/dua_wall_report_reason.dart';
import 'datasources/dua_wall_remote_datasource.dart';
import 'models/dua_wall_admin_item_model.dart';
import 'models/dua_wall_my_dua_model.dart';
import 'models/dua_wall_post_model.dart';

final duaWallRepoProvider = Provider((ref) => DuaWallRepo(remote: ref.read(duaWallRemoteDataProvider)));

class DuaWallRepo {
  DuaWallRepo({required this.remote});

  final DuaWallRemoteDatasource remote;

  Future<SuccessOrError<DuaWallMyStatusModel>> myStatus() => Failure.exceptionsCatcher(remote.myStatus);
  Future<SuccessOrError<List<DuaWallPostModel>>> feed({
    required List<String> languages,
    required DateTime sessionStart,
    DuaWallFeedCursor? cursor,
    int limit = 20,
  }) => Failure.exceptionsCatcher(
    () => remote.feed(languages: languages, sessionStart: sessionStart, cursor: cursor, limit: limit),
  );
  Future<SuccessOrError<void>> markSeen(List<String> ids) => Failure.exceptionsCatcher(() => remote.markSeen(ids));
  Future<SuccessOrError<int>> ameen(String id) => Failure.exceptionsCatcher(() => remote.ameen(id));
  Future<SuccessOrError<void>> report(String id, DuaWallReportReason reason, {String? details}) =>
      Failure.exceptionsCatcher(() => remote.report(id, reason, details: details));
  Future<SuccessOrError<DuaWallMyDuaModel>> post({
    required String body,
    required bool isAnonymous,
    required String language,
  }) => Failure.exceptionsCatcher(() => remote.post(body: body, isAnonymous: isAnonymous, language: language));
  Future<SuccessOrError<DuaWallMyDuaModel>> update({
    required String id,
    required String body,
    required bool isAnonymous,
  }) => Failure.exceptionsCatcher(() => remote.update(id: id, body: body, isAnonymous: isAnonymous));
  Future<SuccessOrError<void>> delete(String id) => Failure.exceptionsCatcher(() => remote.delete(id));
  Future<SuccessOrError<List<DuaWallMyDuaModel>>> myDuas({DuaWallMyDuaModel? after, int limit = 20}) =>
      Failure.exceptionsCatcher(() => remote.myDuas(after: after, limit: limit));
  Future<SuccessOrError<List<DuaWallAdminItemModel>>> adminReports({String status = 'under_review', int offset = 0}) =>
      Failure.exceptionsCatcher(() => remote.adminReports(status: status, offset: offset));
  Future<SuccessOrError<void>> adminDecide(String id, {required bool restore, String? note}) =>
      Failure.exceptionsCatcher(() => remote.adminDecide(id, restore: restore, note: note));
}

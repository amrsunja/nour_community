import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../models/dhikr_model.dart';
import '../models/dhikr_progress_model.dart';
import '../models/dhikr_tap_batch_model.dart';

final dhikrRemoteDataProvider = Provider(
  (ref) => DhikrRemoteDatasource(),
);

class DhikrRemoteDatasource {
  static const _dhikrsTable = 'dhikrs';
  static const _progressTable = 'dhikr_progress';
  static const _ajrLogTable = 'ajr_log';

  /// Device-local calendar date (`YYYY-MM-DD`). The "day" must follow the
  /// user's wall clock, not UTC — otherwise progress rolls over at UTC
  /// midnight (3–4am in MENA) and late-night dhikr lands on the wrong day.
  /// Read + write both use this, so the progress feature stays self-consistent.
  String get _today {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  String _requireUserId() {
    final authUser = supabaseClient.auth.currentUser;
    if (authUser == null) {
      throw ServerException(
        type: .unauthorized,
        messageKey: ApiErrorKey.userNotAuthenticated,
      );
    }
    return authUser.id;
  }

  Future<List<DhikrModel>> getDhikrs() async {
    try {
      final response = await supabaseClient
          .from(_dhikrsTable)
          .select()
          .eq('is_active', true)
          .order('id', ascending: true);

      return (response as List)
          .map((e) => DhikrModel.fromJson(e))
          .toList();
    } catch (e) {
      talker.error(e);
      throw ServerException(type: .badRequest, messageKey: ApiErrorKey.dhikrsLoadFailed);
    }
  }

  /// Today's progress rows for the authenticated user.
  Future<List<DhikrProgressModel>> getTodayProgress() async {
    final userId = _requireUserId();

    try {
      final response = await supabaseClient
          .from(_progressTable)
          .select()
          .eq('user_id', userId)
          .eq('progress_date', _today);

      return (response as List)
          .map((e) => DhikrProgressModel.fromJson(e))
          .toList();
    } catch (e) {
      talker.error(e);
      throw ServerException(
        type: .badRequest,
        messageKey: ApiErrorKey.dhikrProgressLoadFailed,
      );
    }
  }

  /// Total ajr earned per dhikr *today*, summed from `ajr_log` (one row per
  /// completed cycle). Source of truth for the detail-page stat — survives a
  /// reset since rows are never removed. Returns a `{dhikrId: totalAjr}` map.
  Future<Map<int, int>> getTodayDhikrAjr() async {
    final userId = _requireUserId();

    try {
      final response = await supabaseClient
          .from(_ajrLogTable)
          .select('earned_ajr, source_id')
          .eq('user_id', userId)
          .eq('source', 'dhikr')
          .eq('earned_on', _today);

      final totals = <int, int>{};
      for (final row in response as List) {
        final dhikrId = row['source_id'] as int?;
        if (dhikrId == null) continue;
        totals[dhikrId] = (totals[dhikrId] ?? 0) + (row['earned_ajr'] as int? ?? 0);
      }
      return totals;
    } catch (e) {
      talker.error(e);
      throw ServerException(
        type: .badRequest,
        messageKey: ApiErrorKey.dhikrAjrLoadFailed,
      );
    }
  }

  /// Upserts today's count for [dhikrId]. The DB trigger derives
  /// `is_completed` / ajr — the client only pushes `current_count`.
  Future<DhikrProgressModel> upsertProgress({
    required int dhikrId,
    required int count,
  }) async {
    final userId = _requireUserId();

    try {
      final response = await supabaseClient
          .from(_progressTable)
          .upsert({
            'user_id': userId,
            'dhikr_id': dhikrId,
            'current_count': count,
            'progress_date': _today,
          }, onConflict: 'user_id,dhikr_id,progress_date')
          .select()
          .single();

      return DhikrProgressModel.fromJson(response);
    } catch (e) {
      talker.error(e);
      throw ServerException(
        type: .badRequest,
        messageKey: ApiErrorKey.dhikrProgressSaveFailed,
      );
    }
  }

  static const _addTapsFn = 'fn_widget_add_dhikr';

  /// Errors that will never succeed on a retry (see the function's checks and
  /// `fn_dhikr_progress_guard`). Anything else is worth another try, also a
  /// server where the function doesn't exist yet.
  static const _permanentErrors = {'invalid_batch', 'invalid_delta', 'not_found', 'invalid_progress_date'};

  /// Adds the taps of a home-screen widget to the server count. Repeating the
  /// call is safe. Never throws: the caller keeps or drops the batch.
  Future<DhikrTapResult> addTapBatch(DhikrTapBatchModel batch) async {
    try {
      final res = await supabaseClient.rpc(_addTapsFn, params: {
        'p_batch_id': batch.id,
        'p_dhikr_id': batch.dhikrId,
        'p_day': batch.day,
        'p_delta': batch.count,
      });
      final map = (res as Map).cast<String, dynamic>();
      return map['status'] == 'expired'
          ? const DhikrTapResult.rejected()
          : DhikrTapResult.counted((map['current_count'] as num?)?.toInt() ?? 0);
    } on PostgrestException catch (e) {
      talker.warning('widget taps: ${e.code} ${e.message}');
      return _permanentErrors.contains(e.message) ? const DhikrTapResult.rejected() : const DhikrTapResult.retry();
    } catch (e) {
      talker.warning('widget taps: $e');
      return const DhikrTapResult.retry();
    }
  }
}

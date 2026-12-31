import 'dart:async';
import 'dart:io';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/dua_wall_report_reason.dart';
import '../models/dua_wall_admin_item_model.dart';
import '../models/dua_wall_my_dua_model.dart';
import '../models/dua_wall_post_model.dart';

final duaWallRemoteDataProvider = Provider((ref) => DuaWallRemoteDatasource());

/// Dua Wall RPCs (migration 20261208000000_dua_wall.sql). Every table is
/// RLS-locked: all reads and writes go through SECURITY DEFINER functions
/// that take the user from the JWT and re-check Premium server-side.
class DuaWallRemoteDatasource {
  static const _errorKeys = <String, ApiErrorKey>{
    'premium_required': ApiErrorKey.premiumRequired,
    'account_required': ApiErrorKey.accountRequired,
    'dua_daily_limit': ApiErrorKey.duaDailyLimit,
    'dua_invalid_length': ApiErrorKey.duaInvalidLength,
    'dua_not_found': ApiErrorKey.duaNotFound,
    'cannot_ameen_own_dua': ApiErrorKey.cannotAmeenOwnDua,
    'cannot_report_own_dua': ApiErrorKey.cannotReportOwnDua,
  };

  /// Stable server key → ApiErrorKey (unknown → [fallback]).
  static ApiErrorKey keyFor(String? serverKey, {ApiErrorKey fallback = ApiErrorKey.duaWallActionFailed}) =>
      _errorKeys[serverKey?.trim()] ?? fallback;

  Future<T> _call<T>(
    String fn,
    Future<T> Function() body, {
    ApiErrorKey fallback = ApiErrorKey.duaWallActionFailed,
  }) async {
    if (supabaseClient.auth.currentUser == null) {
      throw ServerException(type: .unauthorized, messageKey: ApiErrorKey.userNotAuthenticated);
    }
    try {
      return await body();
    } on ServerException {
      rethrow;
    } on PostgrestException catch (e) {
      talker.warning('$fn failed: ${e.code} ${e.message}');
      throw ServerException(
        type: .badRequest,
        messageKey: keyFor(e.message, fallback: fallback),
      );
    } on SocketException {
      throw ServerException(type: .noInternet, messageKey: fallback);
    } on TimeoutException {
      throw ServerException(type: .noInternet, messageKey: fallback);
    } catch (e, st) {
      // http ClientException / AuthRetryableFetchException wrap socket errors.
      final s = e.toString();
      if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
        throw ServerException(type: .noInternet, messageKey: fallback);
      }
      talker.handle(e, st, fn);
      throw ServerException(type: .unknown, messageKey: fallback);
    }
  }

  static String _ts(DateTime d) => d.toUtc().toIso8601String();

  static Map<String, dynamic> _map(Object? res) => (res as Map?)?.cast<String, dynamic>() ?? const {};

  Future<DuaWallMyStatusModel> myStatus() => _call('fn_dua_wall_my_status', () async {
    final res = await supabaseClient.rpc('fn_dua_wall_my_status');
    return DuaWallMyStatusModel.fromJson(_map(res));
  }, fallback: ApiErrorKey.duaWallLoadFailed);

  Future<List<DuaWallPostModel>> feed({
    required List<String> languages,
    required DateTime sessionStart,
    DuaWallFeedCursor? cursor,
    int limit = 20,
  }) => _call('fn_dua_wall_feed', () async {
    final res = await supabaseClient.rpc(
      'fn_dua_wall_feed',
      params: {
        'p_languages': languages,
        'p_session_start': _ts(sessionStart),
        'p_cursor_seen': cursor?.seen ?? false,
        'p_cursor_created_at': cursor == null ? null : _ts(cursor.createdAt),
        'p_cursor_id': cursor?.id,
        'p_limit': limit,
      },
    );
    return [for (final r in (res as List? ?? const [])) DuaWallPostModel.fromJson((r as Map).cast<String, dynamic>())];
  }, fallback: ApiErrorKey.duaWallLoadFailed);

  Future<void> markSeen(List<String> ids) => _call('fn_dua_wall_mark_seen', () async {
    if (ids.isEmpty) return;
    await supabaseClient.rpc('fn_dua_wall_mark_seen', params: {'p_ids': ids.take(100).toList()});
  });

  /// Returns the new Ameen count.
  Future<int> ameen(String duaId) => _call('fn_dua_wall_ameen', () async {
    final res = await supabaseClient.rpc('fn_dua_wall_ameen', params: {'p_id': duaId});
    return (_map(res)['ameen_count'] as num?)?.toInt() ?? 0;
  });

  Future<void> report(String duaId, DuaWallReportReason reason, {String? details}) =>
      _call('fn_dua_wall_report', () async {
        await supabaseClient.rpc(
          'fn_dua_wall_report',
          params: {'p_id': duaId, 'p_reason': reason.value, 'p_details': details},
        );
      });

  Future<DuaWallMyDuaModel> post({required String body, required bool isAnonymous, required String language}) =>
      _call('fn_dua_wall_post', () async {
        final res = await supabaseClient.rpc(
          'fn_dua_wall_post',
          params: {'p_body': body.trim(), 'p_is_anonymous': isAnonymous, 'p_language': language},
        );
        return DuaWallMyDuaModel.fromJson(_map(res));
      });

  Future<DuaWallMyDuaModel> update({required String id, required String body, required bool isAnonymous}) =>
      _call('fn_dua_wall_update', () async {
        final res = await supabaseClient.rpc(
          'fn_dua_wall_update',
          params: {'p_id': id, 'p_body': body.trim(), 'p_is_anonymous': isAnonymous},
        );
        return DuaWallMyDuaModel.fromJson(_map(res));
      });

  Future<void> delete(String id) => _call('fn_dua_wall_delete', () async {
    await supabaseClient.rpc('fn_dua_wall_delete', params: {'p_id': id});
  });

  Future<List<DuaWallMyDuaModel>> myDuas({DuaWallMyDuaModel? after, int limit = 20}) =>
      _call('fn_dua_wall_my_duas', () async {
        final res = await supabaseClient.rpc(
          'fn_dua_wall_my_duas',
          params: {
            'p_cursor_created_at': after == null ? null : _ts(after.createdAt),
            'p_cursor_id': after?.id,
            'p_limit': limit,
          },
        );
        return [
          for (final r in (res as List? ?? const [])) DuaWallMyDuaModel.fromJson((r as Map).cast<String, dynamic>()),
        ];
      }, fallback: ApiErrorKey.duaWallLoadFailed);

  // ── Admin (server checks is_admin()) ──────────────────────────────────────

  Future<List<DuaWallAdminItemModel>> adminReports({String status = 'under_review', int offset = 0, int limit = 50}) =>
      _call('fn_admin_dua_wall_reports', () async {
        final res = await supabaseClient.rpc(
          'fn_admin_dua_wall_reports',
          params: {'p_status': status, 'p_limit': limit, 'p_offset': offset},
        );
        return [
          for (final r in (res as List? ?? const []))
            DuaWallAdminItemModel.fromJson((r as Map).cast<String, dynamic>()),
        ];
      }, fallback: ApiErrorKey.duaWallLoadFailed);

  Future<void> adminDecide(String id, {required bool restore, String? note}) =>
      _call('fn_admin_dua_wall_decide', () async {
        await supabaseClient.rpc(
          'fn_admin_dua_wall_decide',
          params: {'p_id': id, 'p_action': restore ? 'restore' : 'remove', 'p_note': note},
        );
      });
}

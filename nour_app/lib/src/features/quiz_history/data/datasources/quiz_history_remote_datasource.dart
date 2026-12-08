import 'dart:async';
import 'dart:io';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/core/utils/typedefs.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/quiz_history_models.dart';

final quizHistoryRemoteDataProvider = Provider((ref) => QuizHistoryRemoteDatasource());

/// Quiz History RPCs (migration 20261209000100_quiz_history.sql). All tables
/// are RLS-locked: access, energy, scoring and ajr are decided server-side.
class QuizHistoryRemoteDatasource {
  static const _errorKeys = <String, ApiErrorKey>{
    'not_authenticated': ApiErrorKey.userNotAuthenticated,
    'premium_required': ApiErrorKey.premiumRequired,
    'qh_disabled': ApiErrorKey.qhDisabled,
    'qh_universe_not_found': ApiErrorKey.qhNotFound,
    'qh_level_not_found': ApiErrorKey.qhNotFound,
    'qh_level_empty': ApiErrorKey.qhNotFound,
    'qh_level_locked': ApiErrorKey.qhLevelLocked,
    'qh_no_energy': ApiErrorKey.qhNoEnergy,
    'qh_attempt_not_found': ApiErrorKey.qhAttemptClosed,
    'qh_attempt_closed': ApiErrorKey.qhAttemptClosed,
    'qh_attempt_incomplete': ApiErrorKey.qhActionFailed,
    'qh_invalid_answer': ApiErrorKey.qhActionFailed,
  };

  static ApiErrorKey keyFor(String? serverKey, {ApiErrorKey fallback = ApiErrorKey.qhActionFailed}) =>
      _errorKeys[serverKey?.trim()] ?? fallback;

  Future<T> _call<T>(
    String fn,
    Future<T> Function() body, {
    ApiErrorKey fallback = ApiErrorKey.qhActionFailed,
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
      throw ServerException(type: .badRequest, messageKey: keyFor(e.message, fallback: fallback));
    } on SocketException {
      throw ServerException(type: .noInternet, messageKey: fallback);
    } on TimeoutException {
      throw ServerException(type: .noInternet, messageKey: fallback);
    } catch (e, st) {
      final s = e.toString();
      if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
        throw ServerException(type: .noInternet, messageKey: fallback);
      }
      talker.handle(e, st, fn);
      throw ServerException(type: .unknown, messageKey: fallback);
    }
  }

  static Json _map(Object? res) => (res as Map?)?.cast<String, dynamic>() ?? const {};

  Future<List<QhUniverse>> universes() => _call('fn_qh_universes', () async {
    final res = await supabaseClient.rpc('fn_qh_universes');
    return [for (final u in (res as List? ?? const [])) QhUniverse.fromJson((u as Map).cast<String, dynamic>())];
  }, fallback: ApiErrorKey.qhLoadFailed);

  Future<QhMap> map(String universeId) => _call('fn_qh_map', () async {
    final res = await supabaseClient.rpc('fn_qh_map', params: {'p_universe': universeId});
    return QhMap.fromJson(_map(res));
  }, fallback: ApiErrorKey.qhLoadFailed);

  Future<QhEnergy> energy() => _call('fn_qh_energy', () async {
    final res = await supabaseClient.rpc('fn_qh_energy');
    return QhEnergy.fromJson(_map(res));
  }, fallback: ApiErrorKey.qhLoadFailed);

  Future<QhAttempt> startLevel(int levelId) => _call('fn_qh_start_level', () async {
    final res = await supabaseClient.rpc('fn_qh_start_level', params: {'p_level_id': levelId});
    return QhAttempt.fromJson(_map(res));
  });

  /// [option] is 1-based (A = 1).
  Future<QhAnswerResult> answer({required String attemptId, required int questionId, required int option}) =>
      _call('fn_qh_answer', () async {
        final res = await supabaseClient.rpc(
          'fn_qh_answer',
          params: {'p_attempt_id': attemptId, 'p_question_id': questionId, 'p_option': option},
        );
        return QhAnswerResult.fromJson(_map(res));
      });

  Future<QhFinishResult> finish(String attemptId) => _call('fn_qh_finish', () async {
    final res = await supabaseClient.rpc('fn_qh_finish', params: {'p_attempt_id': attemptId});
    return QhFinishResult.fromJson(_map(res));
  });
}

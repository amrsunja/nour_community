import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/family_code.dart';
import '../models/family_goal_model.dart';
import '../models/family_invite_model.dart';
import '../models/family_leaderboard_entry_model.dart';
import '../models/family_overview_model.dart';

final familyRemoteDataProvider = Provider((ref) => FamilyRemoteDatasource());

/// Family Pack RPCs (docs/v2_premium/05 §5–§9). Every call is a SECURITY
/// DEFINER function that checks membership server-side and returns
/// whitelisted columns; there is no direct table access.
///
/// `fn_family_join` / `fn_family_preview_invite` answer `{ok:false,error}` for
/// business failures (the failed attempt must be committed for rate
/// limiting); the other RPCs raise stable snake_case keys.
class FamilyRemoteDatasource {
  static const _errorKeys = <String, ApiErrorKey>{
    'account_required': ApiErrorKey.accountRequired,
    'invite_invalid': ApiErrorKey.inviteInvalid,
    'invite_expired': ApiErrorKey.inviteExpired,
    'family_full': ApiErrorKey.familyFull,
    'family_inactive': ApiErrorKey.familyInactive,
    'already_in_family': ApiErrorKey.alreadyInFamily,
    'already_member': ApiErrorKey.alreadyMember,
    'cannot_join_own_family': ApiErrorKey.cannotJoinOwnFamily,
    'family_join_limit': ApiErrorKey.familyJoinLimit,
    'too_many_attempts': ApiErrorKey.tooManyAttempts,
    'too_many_invites': ApiErrorKey.tooManyInvites,
    'not_family_owner': ApiErrorKey.notFamilyOwner,
    'not_family_member': ApiErrorKey.notFamilyMember,
    'owner_cannot_leave': ApiErrorKey.ownerCannotLeave,
    'family_goal_limit': ApiErrorKey.familyGoalLimit,
    'family_goal_duplicate': ApiErrorKey.familyGoalDuplicate,
    'invalid_goal': ApiErrorKey.familyGoalInvalid,
    'ramadan_not_active': ApiErrorKey.ramadanNotActive,
    'invalid_name': ApiErrorKey.familyInvalidName,
  };

  /// Stable server key → ApiErrorKey (unknown → [fallback]).
  static ApiErrorKey keyFor(String? serverKey, {ApiErrorKey fallback = ApiErrorKey.familyActionFailed}) =>
      _errorKeys[serverKey?.trim()] ?? fallback;

  void _requireUser() {
    if (supabaseClient.auth.currentUser == null) {
      throw ServerException(type: .unauthorized, messageKey: ApiErrorKey.userNotAuthenticated);
    }
  }

  Future<T> _call<T>(String fn, Future<T> Function() body, {ApiErrorKey fallback = ApiErrorKey.familyActionFailed}) async {
    _requireUser();
    try {
      return await body();
    } on ServerException {
      rethrow;
    } on PostgrestException catch (e) {
      talker.warning('$fn failed: ${e.code} ${e.message}');
      throw ServerException(type: .badRequest, messageKey: keyFor(e.message, fallback: fallback));
    } catch (e, st) {
      talker.handle(e, st, fn);
      throw ServerException(type: .unknown, messageKey: fallback);
    }
  }

  /// Unwraps `{ok, data | error}`.
  Map<String, dynamic> _unwrap(Object? res) {
    final map = (res as Map?)?.cast<String, dynamic>() ?? const {};
    if (map['ok'] == true) return (map['data'] as Map?)?.cast<String, dynamic>() ?? const {};
    throw ServerException(type: .badRequest, messageKey: keyFor(map['error'] as String?));
  }

  Future<FamilyOverviewModel> overview() => _call('fn_family_overview', () async {
        final res = await supabaseClient.rpc('fn_family_overview');
        return FamilyOverviewModel.fromJson((res as Map).cast<String, dynamic>());
      }, fallback: ApiErrorKey.familyLoadFailed);

  Future<FamilyInviteModel> createInvite({bool forceNew = false}) => _call('fn_family_create_invite', () async {
        final res = await supabaseClient.rpc('fn_family_create_invite', params: {'p_force_new': forceNew});
        return FamilyInviteModel.fromJson((res as Map).cast<String, dynamic>());
      });

  Future<void> revokeInvite(String inviteId) => _call('fn_family_revoke_invite', () async {
        await supabaseClient.rpc('fn_family_revoke_invite', params: {'p_invite_id': inviteId});
      });

  /// [code] must already be validated with [FamilyCode] (R4.6).
  Future<FamilyInvitePreviewModel> previewInvite(String code) => _call('fn_family_preview_invite', () async {
        final normalized = FamilyCode.parse(code);
        if (normalized == null) {
          throw ServerException(type: .badRequest, messageKey: ApiErrorKey.inviteInvalid);
        }
        final res = await supabaseClient.rpc('fn_family_preview_invite', params: {'p_code': normalized});
        return FamilyInvitePreviewModel.fromJson(_unwrap(res));
      });

  Future<FamilyOverviewModel> join(String code) => _call('fn_family_join', () async {
        final normalized = FamilyCode.parse(code);
        if (normalized == null) {
          throw ServerException(type: .badRequest, messageKey: ApiErrorKey.inviteInvalid);
        }
        final res = await supabaseClient.rpc('fn_family_join', params: {'p_code': normalized});
        return FamilyOverviewModel.fromJson(_unwrap(res));
      });

  Future<void> leave() => _call('fn_family_leave', () async {
        await supabaseClient.rpc('fn_family_leave');
      });

  Future<void> removeMember(String userId) => _call('fn_family_remove_member', () async {
        await supabaseClient.rpc('fn_family_remove_member', params: {'p_user': userId});
      });

  Future<void> dissolve() => _call('fn_family_dissolve', () async {
        await supabaseClient.rpc('fn_family_dissolve');
      });

  Future<void> rename(String? name) => _call('fn_family_rename', () async {
        await supabaseClient.rpc('fn_family_rename', params: {'p_name': name});
      });

  Future<List<FamilyLeaderboardEntryModel>> leaderboard(FamilyLeaderboardPeriod period) =>
      _call('fn_family_leaderboard', () async {
        final res = await supabaseClient.rpc('fn_family_leaderboard', params: {'p_period': period.name});
        return [
          for (final r in (res as List? ?? const []))
            FamilyLeaderboardEntryModel.fromJson((r as Map).cast<String, dynamic>()),
        ];
      }, fallback: ApiErrorKey.familyLoadFailed);

  Future<List<FamilyGoalModel>> goals({bool includePast = false}) => _call('fn_family_goals', () async {
        final res = await supabaseClient.rpc('fn_family_goals', params: {'p_include_past': includePast});
        return FamilyGoalModel.listFromJson(res);
      }, fallback: ApiErrorKey.familyLoadFailed);

  Future<List<FamilyGoalTemplateModel>> goalTemplates() => _call('family_goal_templates', () async {
        final rows = await supabaseClient
            .from('family_goal_templates')
            .select('kind, target_per_member, duration_days, sort_order')
            .eq('is_enabled', true)
            .order('sort_order');
        return [
          for (final r in rows) ?FamilyGoalTemplateModel.tryParse(r),
        ];
      }, fallback: ApiErrorKey.familyLoadFailed);

  Future<FamilyGoalModel?> createGoal(FamilyGoalKind kind) => _call('fn_family_create_goal', () async {
        final res = await supabaseClient.rpc('fn_family_create_goal', params: {'p_kind': kind.value});
        return FamilyGoalModel.tryParse((res as Map).cast<String, dynamic>());
      });

  Future<void> cancelGoal(String goalId) => _call('fn_family_cancel_goal', () async {
        await supabaseClient.rpc('fn_family_cancel_goal', params: {'p_goal_id': goalId});
      });
}

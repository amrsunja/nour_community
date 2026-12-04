import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/premium_status_model.dart';

final premiumRemoteDataProvider = Provider((ref) => PremiumRemoteDatasource());

/// Server side of Premium. The server is the source of truth (D1/D2):
///   * `fn_my_premium_status` — live computation for the caller
///   * `subscription-sync`    — RevenueCat → server snapshot (JWT user only)
///   * `user_entitlements`    — realtime signal (self-read RLS)
///   * `fn_mark_onboarding_paywall_shown` — once-in-a-lifetime flag
class PremiumRemoteDatasource {
  static const _entitlementsTable = 'user_entitlements';

  String _requireUserId() {
    final user = supabaseClient.auth.currentUser;
    if (user == null) {
      throw ServerException(type: .unauthorized, messageKey: ApiErrorKey.userNotAuthenticated);
    }
    return user.id;
  }

  Future<PremiumStatusModel> getMyStatus() async {
    _requireUserId();
    try {
      final rows = await supabaseClient.rpc('fn_my_premium_status');
      final row = rows is List ? (rows.isEmpty ? null : rows.first) : rows;
      if (row is! Map) return PremiumStatusModel.free;
      return PremiumStatusModel.fromJson(row.cast<String, dynamic>());
    } catch (e, st) {
      talker.handle(e, st, 'premium_status');
      throw ServerException(type: .badRequest, messageKey: ApiErrorKey.premiumStatusLoadFailed);
    }
  }

  /// Asks the server to fetch the RevenueCat snapshot. Never trusted from
  /// the store callback alone (R4.4).
  Future<PremiumStatusModel> sync() async {
    _requireUserId();
    try {
      final res = await supabaseClient.functions.invoke('subscription-sync', body: const {});
      final data = res.data;
      final status = data is Map ? data['status'] : null;
      if (status is! Map) return PremiumStatusModel.free;
      return PremiumStatusModel.fromJson(status.cast<String, dynamic>());
    } on FunctionException catch (e) {
      final details = e.details;
      final key = details is Map ? details['error'] : null;
      talker.warning('subscription-sync failed: ${e.status} $key');
      throw ServerException(
        type: e.status == 403 ? .forbiden : .badRequest,
        messageKey: key == 'account_required' ? ApiErrorKey.accountRequired : ApiErrorKey.storeSyncFailed,
        code: e.status,
      );
    } catch (e, st) {
      talker.handle(e, st, 'subscription_sync');
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.storeSyncFailed);
    }
  }

  /// Realtime signal: emits whenever the caller's cached entitlement row
  /// changes. Consumers re-fetch [getMyStatus] (the RPC carries fields the
  /// row doesn't, e.g. management URL, owner name).
  Stream<DateTime?> watchEntitlement() {
    final userId = _requireUserId();
    return supabaseClient
        .from(_entitlementsTable)
        .stream(primaryKey: ['user_id'])
        .eq('user_id', userId)
        .map((rows) => rows.isEmpty ? null : DateTime.tryParse(rows.first['updated_at'] as String? ?? ''));
  }

  Future<void> markOnboardingPaywallShown() async {
    _requireUserId();
    try {
      await supabaseClient.rpc('fn_mark_onboarding_paywall_shown');
    } catch (e, st) {
      talker.handle(e, st, 'onboarding_paywall_mark');
      throw ServerException(type: .badRequest, messageKey: ApiErrorKey.premiumStatusLoadFailed);
    }
  }
}

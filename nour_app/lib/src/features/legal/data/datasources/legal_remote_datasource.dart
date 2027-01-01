import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/legal_context.dart';

final legalRemoteDataProvider = Provider((ref) => LegalRemoteDatasource());

/// Records the user's acceptance of the legal texts. The server picks the
/// version (`app_config.legal_terms_version`) and the document list; the app
/// only says which account type is being created.
class LegalRemoteDatasource {
  /// Returns the accepted version.
  Future<String> acceptTerms({required LegalContext context, String? locale}) async {
    if (supabaseClient.auth.currentUser == null) {
      throw ServerException(type: .unauthorized, messageKey: ApiErrorKey.userNotAuthenticated);
    }
    try {
      final res = await supabaseClient.rpc('fn_accept_legal_terms', params: {
        'p_context': context.value,
        'p_locale': locale,
      });
      return res as String? ?? '';
    } on PostgrestException catch (e) {
      talker.warning('fn_accept_legal_terms failed: ${e.code} ${e.message}');
      throw ServerException(type: .badRequest, messageKey: ApiErrorKey.legalAcceptFailed);
    } catch (e, st) {
      talker.handle(e, st, 'fn_accept_legal_terms');
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.legalAcceptFailed);
    }
  }
}

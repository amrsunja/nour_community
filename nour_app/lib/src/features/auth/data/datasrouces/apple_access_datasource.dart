import 'dart:io' show Platform;

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

final appleAccessDataProvider = Provider((ref) => AppleAccessDatasource());

/// Ends the Sign in with Apple authorization of the account being deleted.
///
/// No Apple token is stored anywhere: Apple is asked again for a single-use
/// code, which our edge function `revoke-apple-token` exchanges and revokes.
class AppleAccessDatasource {
  static const _fn = 'revoke-apple-token';

  /// Above the two 6 s Apple calls made by the edge function.
  static const _serverTimeout = Duration(seconds: 15);

  static const _stateTimeout = Duration(seconds: 5);

  final bool _isIOS;
  final Future<CredentialState> Function(String appleUserId) _credentialState;
  final Future<String> Function() _requestCode;
  final Future<void> Function(String code) _revokeOnServer;

  AppleAccessDatasource({
    bool? isIOS,
    Future<CredentialState> Function(String appleUserId)? credentialState,
    Future<String> Function()? requestCode,
    Future<void> Function(String code)? revokeOnServer,
  })  : _isIOS = isIOS ?? Platform.isIOS,
        _credentialState = credentialState ?? SignInWithApple.getCredentialState,
        _requestCode = requestCode ?? _requestAppleCode,
        _revokeOnServer = revokeOnServer ?? _invokeRevoke;

  /// Returns true when Nour no longer has access to the Apple Account, false
  /// when the user has to remove it there (Android, Apple sheet dismissed,
  /// Apple or our function unreachable…).
  ///
  /// NEVER throws: a failed revocation must not block the account deletion.
  Future<bool> revoke({String? appleUserId}) async {
    if (!_isIOS) return false;

    try {
      switch (await _stateOf(appleUserId)) {
        case CredentialState.revoked:
          return true;
        case CredentialState.notFound:
          // The phone uses another Apple Account: asking for a code would
          // authorize Nour on that one instead.
          return false;
        case CredentialState.authorized:
        case null:
          break;
      }

      final code = await _requestCode();
      await _revokeOnServer(code).timeout(_serverTimeout);
      return true;
    } catch (e) {
      // Never log the exception itself: only our error key or its type.
      talker.warning('$_fn failed: ${e is FunctionException ? e.details : e.runtimeType}');
      return false;
    }
  }

  /// Null when unknown: the Apple sheet then decides.
  Future<CredentialState?> _stateOf(String? appleUserId) async {
    if (appleUserId == null) return null;
    try {
      return await _credentialState(appleUserId).timeout(_stateTimeout);
    } catch (_) {
      return null;
    }
  }

  static Future<String> _requestAppleCode() async {
    final credential = await SignInWithApple.getAppleIDCredential(scopes: const []);
    return credential.authorizationCode;
  }

  static Future<void> _invokeRevoke(String code) async {
    await supabaseClient.functions.invoke(_fn, body: {'authorizationCode': code});
  }
}

import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/env_services.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/auth/domain/connected_account_name.dart';

final authRemoteDataProvider = Provider(
  (ref) => AuthRemoteDatasource(),
);

/// What Apple returned for one sign in, before the account is connected.
typedef AppleSignInCredential = ({
  String idToken,
  String rawNonce,
  String? email,

  /// Apple's stable user id (`sub`).
  String? appleUserId,

  /// Only sent the FIRST time the user authorizes Nour, null afterwards.
  String? name,
});

class AuthRemoteDatasource {

  Future<void> signInAnonymously() async {
    try {
      await supabaseClient.auth.signInAnonymously();
    } catch (e) {
      talker.info(e);
      throw ServerException(type: .forbiden, messageKey: ApiErrorKey.authAnonymousFailed);
    }
  }

  Future<bool> isAuthenticated() async {
    // Supabase persists the session locally; if a session is present,
    // the user is considered authenticated.
    return supabaseClient.auth.currentSession != null;
  }

  /// True when there is no session OR the active session is anonymous.
  /// Synchronous: reads the locally persisted Supabase user.
  bool isAnonymous() => supabaseClient.auth.currentUser?.isAnonymous ?? true;

  /// Email bound to the active (permanent) account, if any.
  String? currentEmail() => supabaseClient.auth.currentUser?.email;

  /// Name shared by the connected Google / Apple account, if any.
  String? currentAccountName() {
    final user = supabaseClient.auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    return connectedAccountName(
      userMetadata: user.userMetadata,
      identitiesData: (user.identities ?? const []).map((i) => i.identityData),
    );
  }

  /// True when Sign in with Apple is linked to the active account.
  bool isAppleAccount() {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return false;
    final providers = user.appMetadata['providers'];
    return (providers is List && providers.contains('apple')) ||
        (user.identities ?? const []).any((i) => i.provider == 'apple');
  }

  /// Apple's stable user id (`sub`) linked to the active account, if known.
  String? appleUserId() {
    for (final identity in supabaseClient.auth.currentUser?.identities ?? const <UserIdentity>[]) {
      if (identity.provider == 'apple') return identity.id;
    }
    return null;
  }

  Future<bool> logout() async {
    // Supabase persists the session locally; if a session is present,
    // the user is considered authenticated.
    await supabaseClient.auth.signOut();
    return supabaseClient.auth.currentSession != null;
  }

  /// Permanently deletes the current (PERMANENT) account.
  ///
  /// Calls the `delete_account` SECURITY DEFINER RPC, which removes the caller's
  /// auth.users row and cascades to all owned data. The local session is then
  /// cleared via [signOut] — the JWT is technically still valid until expiry but
  /// the user it references no longer exists.
  Future<void> deleteUser() async {
    try {
      await supabaseClient.rpc('delete_account');
      await supabaseClient.auth.signOut();
    } on AuthException catch (e) {
      talker.info(e.message);
      throw ServerException(type: .badRequest, message: e.message);
    } catch (e) {
      talker.info(e);
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.authDeleteFailed);
    }
  }


  /// Starts the connect-email flow from the current ANONYMOUS session.
  ///
  /// Returns `true` when an OTP was sent and the caller must finish via
  /// [verifyEmailOtp]; `false` when the email was linked INSTANTLY (no OTP).
  ///
  /// - [email] NOT in db  -> [updateUser] attaches it to the current anonymous
  ///   user. With "Confirm email" OFF this applies immediately: the anonymous
  ///   user becomes permanent keeping the same `auth.uid()`, so all owned rows
  ///   (progress, ajr logs, streaks, favorites…) stay attached. No OTP.
  /// - [email] IN db -> the account already exists; we cannot merge it into the
  ///   anonymous user. Send a passwordless OTP ([shouldCreateUser] = false);
  ///   [verifyEmailOtp] then signs into that pre-existing account (the current
  ///   anonymous session is discarded).
  Future<bool> startEmailAuth({required String email}) async {
    try {
      final hasSession = supabaseClient.auth.currentSession != null;
      final exists = await _emailExists(email);

      if (exists || !hasSession) {
        // Existing account — or NO local session to attach the email to
        // (anonymous bootstrap failed / signed out): passwordless OTP.
        // shouldCreateUser covers the sessionless-new-email case.
        await supabaseClient.auth.signInWithOtp(
          email: email,
          shouldCreateUser: !exists,
        );
        return true; // OTP sent — caller must verify.
      }

      await supabaseClient.auth.updateUser(
        UserAttributes(email: email),
      );
      return false; // Linked instantly — user is already signed in.
    } on AuthException catch (e) {
      talker.info(e.message);
      throw ServerException(type: .badRequest, message: e.message);
    } on ServerException {
      rethrow;
    } catch (e) {
      talker.info(e);
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.authStartFailed);
    }
  }

  /// True if a PERMANENT (non-anonymous) account already owns [email].
  Future<bool> _emailExists(String email) async {
    try {
      final result = await supabaseClient.rpc(
        'email_exists',
        params: {'p_email': email.trim()},
      );
      return result == true;
    } catch (e) {
      talker.info(e);
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.authCheckEmailFailed);
    }
  }

  /// Verifies the [token] for the EXISTING-account path of [startEmailAuth]
  /// (the one that returned `true`). On success the session is the pre-existing
  /// email account; the prior anonymous session is replaced.
  Future<void> verifyEmailOtp({
    required String email,
    required String token,
  }) async {
    try {
      await supabaseClient.auth.verifyOTP(
        email: email,
        token: token,
        type: OtpType.email,
      );
    } on AuthException catch (e) {
      talker.info(e.message);
      throw ServerException(type: .unauthorized, message: e.message);
    } catch (e) {
      talker.info(e);
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.authCodeVerificationFailed);
    }
  }

  /// Native Google sign in connected to the current ANONYMOUS session.
  ///
  /// Mirrors the email flow: when the session is anonymous and the Google email
  /// is NOT already owned by a permanent account, the identity is LINKED to the
  /// anonymous user via [linkIdentityWithIdToken] keeping the same `auth.uid()`,
  /// so all owned rows stay attached. Otherwise (existing account, or an already
  /// permanent session) it falls back to [signInWithIdToken].
  /// Configure the provider in the Supabase dashboard and the client ids in
  /// [EnvServices]. "Enable Manual Linking" must be ON in Auth settings.
  Future<void> signInWithGoogle() async {
    try {
      final googleSignIn = GoogleSignIn(
        // 6.x: clientId must be null on Android (the app is identified by
        // package name + SHA-1). Passing the Android client id here breaks the
        // token audience and crashes signIn(). iOS still needs its clientId.
        clientId: Platform.isIOS ? EnvServices.googleIosClientId : null,
        serverClientId: EnvServices.googleWebClientId,
      );

      final account = await googleSignIn.signIn();
      if (account == null) {
        // User aborted the picker.
        throw ServerException(type: .cancel, messageKey: ApiErrorKey.authSignInCancelled);
      }

      final auth = await account.authentication;
      final idToken = auth.idToken;
      final accessToken = auth.accessToken;

      if (idToken == null) {
        throw ServerException(type: .unauthorized, messageKey: ApiErrorKey.authMissingGoogleToken);
      }

      await _connectIdentity(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
        email: account.email,
      );
      await saveAccountName(cleanAccountName([account.displayName]));
    } on ServerException {
      rethrow;
    } on AuthException catch (e) {
      talker.info(e.message);
      throw ServerException(type: .badRequest, message: e.message);
    } catch (e) {
      talker.info(e);
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.authGoogleFailed);
    }
  }

  /// Step 1 of the native Apple sign in: shows the Apple sheet (hashed nonce).
  ///
  /// Apple only returns the email on the FIRST authorization, so the email is
  /// read from the id-token `email` claim rather than the credential. The name
  /// is also returned only once and is NOT in the id-token, so Supabase never
  /// sees it: the caller must store it before [connectApple], which can fail.
  Future<AppleSignInCredential> requestAppleCredential() {
    return _guardApple(() async {
      final rawNonce = _generateNonce();
      final hashedNonce = _sha256(rawNonce);

      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
      );

      final idToken = credential.identityToken;
      if (idToken == null) {
        throw ServerException(type: .unauthorized, messageKey: ApiErrorKey.authMissingAppleToken);
      }

      final name = cleanAccountName([credential.givenName, credential.familyName]);
      final email = credential.email ?? _claimFromJwt(idToken, 'email');
      // Never log the name or the email themselves.
      talker.info('Apple sign in: name shared = ${name != null}, email shared = ${email != null}');

      return (
        idToken: idToken,
        rawNonce: rawNonce,
        email: email,
        appleUserId: _claimFromJwt(idToken, 'sub'),
        name: name,
      );
    });
  }

  /// Step 2: connects the Apple identity to the current ANONYMOUS session.
  /// Same link-or-signin logic as [signInWithGoogle].
  Future<void> connectApple(AppleSignInCredential credential) {
    return _guardApple(
      () => _connectIdentity(
        provider: OAuthProvider.apple,
        idToken: credential.idToken,
        nonce: credential.rawNonce,
        email: credential.email,
      ),
    );
  }

  Future<T> _guardApple<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ServerException {
      rethrow;
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw ServerException(type: .cancel, messageKey: ApiErrorKey.authSignInCancelled);
      }
      talker.info(e.message);
      throw ServerException(type: .badRequest, message: e.message);
    } on AuthException catch (e) {
      talker.info(e.message);
      throw ServerException(type: .badRequest, message: e.message);
    } catch (e) {
      talker.info(e);
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.authAppleFailed);
    }
  }

  /// Connects an OAuth id-token identity to the active session, mirroring the
  /// email-link logic of [startEmailAuth]:
  ///
  /// - ANONYMOUS session + [email] NOT owned by a permanent account ->
  ///   [linkIdentityWithIdToken] attaches the identity to the current anonymous
  ///   user, keeping the same `auth.uid()`. All owned rows stay attached.
  /// - ANONYMOUS session + no [email] (Apple does not always share it) -> the
  ///   link is still tried, otherwise the guest's progress would be lost.
  /// - existing permanent account (or already-permanent session) ->
  ///   [signInWithIdToken] signs into that account; the anonymous session is
  ///   discarded (same trade-off as the OTP existing-account path).
  ///
  /// Requires "Enable Manual Linking" in the Supabase Auth settings.
  Future<void> _connectIdentity({
    required OAuthProvider provider,
    required String idToken,
    String? accessToken,
    String? nonce,
    required String? email,
  }) async {
    // Linking requires an ACTUAL anonymous session. isAnonymous() alone is not
    // enough: it returns true when there is no session at all (anonymous
    // bootstrap failed / signed out), and in that state the email_exists RPC
    // runs as `anon` -> 42501 permission denied, which used to abort the whole
    // Google/Apple login.
    var canLink = supabaseClient.auth.currentSession != null &&
        isAnonymous();
    final hasEmail = email != null && email.isNotEmpty;

    if (canLink && hasEmail) {
      try {
        canLink = !(await _emailExists(email));
      } on ServerException {
        // The availability check is an optimization — never block login on it.
        // Optimistically try the link; the AuthException fallback below
        // handles the case where the account actually exists.
      }
    }

    if (canLink) {
      try {
        await supabaseClient.auth.linkIdentityWithIdToken(
          provider: provider,
          idToken: idToken,
          accessToken: accessToken,
          nonce: nonce,
        );
        return;
      } on AuthException catch (e) {
        // The identity/email is already owned by another user even though
        // _emailExists missed it (or was unavailable) -> fall through to a
        // normal id-token sign in.
        // Without an email the link is best effort: never block the login.
        if (hasEmail && e.code != 'identity_already_exists' && e.code != 'email_exists') {
          rethrow;
        }
      }
    }

    await supabaseClient.auth.signInWithIdToken(
      provider: provider,
      idToken: idToken,
      accessToken: accessToken,
      nonce: nonce,
    );
  }

  /// Keeps the provider [name] in the auth user metadata, unless it already
  /// holds one. Best effort: a missing name never fails the sign in. Returns
  /// false when [name] could not be saved.
  Future<bool> saveAccountName(String? name) async {
    if (name == null) return true;
    final metadata = supabaseClient.auth.currentUser?.userMetadata;
    if (connectedAccountName(userMetadata: metadata) != null) return true;
    try {
      await supabaseClient.auth.updateUser(
        UserAttributes(data: {'full_name': name}),
      );
      return true;
    } catch (e) {
      talker.warning('saveAccountName failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Reads a text [claim] from an unverified JWT payload. The token is still
  /// verified server-side by Supabase; this is only used to decide the link vs
  /// sign-in branch and to match a locally stored name.
  String? _claimFromJwt(String token, String claim) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = json.decode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Map<String, dynamic>;
      final value = payload[claim];
      return value is String ? value : null;
    } catch (_) {
      return null;
    }
  }

  String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }

  String _sha256(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }
}

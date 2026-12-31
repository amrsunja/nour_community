import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import 'datasrouces/apple_access_datasource.dart';
import 'datasrouces/auth_local_datasource.dart';
import 'datasrouces/auth_remote_datasource.dart';

final authRepoProvider = Provider(
  (ref) => AuthRepo(
    localDatasource: ref.read(authLocalDataProvider),
    remoteDatasource: ref.read(authRemoteDataProvider),
    appleAccessDatasource: ref.read(appleAccessDataProvider),
  ),
);

class AuthRepo {
  final AuthLocalDatasource localDatasource;
  final AuthRemoteDatasource remoteDatasource;
  final AppleAccessDatasource appleAccessDatasource;

  AuthRepo({
    required this.localDatasource,
    required this.remoteDatasource,
    required this.appleAccessDatasource,
  });

  Future<SuccessOrError<void>> signInAnonymously() async {
		return await Failure.exceptionsCatcher(() async {
      await remoteDatasource.signInAnonymously();
		});
  }

  Future<SuccessOrError<bool>> isAuthenticated() async {
		return await Failure.exceptionsCatcher(() async {
      return remoteDatasource.isAuthenticated();
		});
  }

  Future<SuccessOrError<bool>> logout() async {
		return await Failure.exceptionsCatcher(() async {
      return remoteDatasource.logout();
		});
  }

  /// Synchronous session snapshots backed by the locally persisted user.
  bool isAnonymousSession() => remoteDatasource.isAnonymous();

  String? currentEmail() => remoteDatasource.currentEmail();

  /// Name shared by the connected Google / Apple account, if any.
  ///
  /// Also saves an Apple name still waiting on the phone because the first
  /// sign in, or the save itself, failed.
  Future<String?> resolveAccountName() async {
    final appleUserId = remoteDatasource.appleUserId();
    final pending = appleUserId == null
        ? null
        : await localDatasource.pendingAppleName(appleUserId);
    if (pending != null && await remoteDatasource.saveAccountName(pending)) {
      await localDatasource.clearPendingAppleName();
    }
    return remoteDatasource.currentAccountName() ?? pending;
  }

  bool isAppleAccount() => remoteDatasource.isAppleAccount();

  /// Returns `true` when an OTP was sent (existing account -> must verify),
  /// `false` when the email was linked instantly to the anonymous session.
  Future<SuccessOrError<bool>> startEmailAuth({required String email}) async {
		return await Failure.exceptionsCatcher<bool>(() async {
      return await remoteDatasource.startEmailAuth(email: email);
		});
  }

  Future<SuccessOrError<void>> verifyEmailOtp({
    required String email,
    required String token,
  }) async {
		return await Failure.exceptionsCatcher<void>(() async {
      await remoteDatasource.verifyEmailOtp(email: email, token: token);
		});
  }

  Future<SuccessOrError<void>> signInWithGoogle() async {
		return await Failure.exceptionsCatcher<void>(() async {
      await remoteDatasource.signInWithGoogle();
		});
  }

  Future<SuccessOrError<void>> signInWithApple() async {
		return await Failure.exceptionsCatcher<void>(() async {
      final credential = await remoteDatasource.requestAppleCredential();
      // Apple never sends the name again: keep it before anything can fail.
      final appleUserId = credential.appleUserId;
      final name = credential.name;
      if (appleUserId != null && name != null) {
        await localDatasource.savePendingAppleName(appleUserId: appleUserId, name: name);
      }
      await remoteDatasource.connectApple(credential);
      if (name != null && await remoteDatasource.saveAccountName(name)) {
        await localDatasource.clearPendingAppleName();
      }
		});
  }

  /// Ends the Sign in with Apple authorization before an account deletion.
  ///
  /// Returns false when the user has to remove Nour from their Apple Account
  /// themselves. Never fails: the deletion goes on whatever the result is.
  /// Accounts without Apple (anonymous, email, Google) have nothing to revoke.
  Future<bool> revokeAppleAccess() async {
    if (!remoteDatasource.isAppleAccount()) return true;
    return appleAccessDatasource.revoke(appleUserId: remoteDatasource.appleUserId());
  }

  Future<SuccessOrError<void>> deleteUser() async {
		return await Failure.exceptionsCatcher<void>(() async {
      await remoteDatasource.deleteUser();
      await localDatasource.clearPendingAppleName();
		});
  }
}

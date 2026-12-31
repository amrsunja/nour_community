import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/auth/data/auth_repo.dart';
import 'package:nour/src/features/auth/data/datasrouces/apple_access_datasource.dart';
import 'package:nour/src/features/auth/data/datasrouces/auth_local_datasource.dart';
import 'package:nour/src/features/auth/data/datasrouces/auth_remote_datasource.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

const _appleUserId = '001234.abcdef.0123';

class _Calls {
  final List<String> log = [];

  AppleAccessDatasource datasource({
    bool isIOS = true,
    CredentialState state = CredentialState.authorized,
    Object? stateError,
    Object? codeError,
    Object? serverError,
    Future<void>? serverGate,
  }) {
    return AppleAccessDatasource(
      isIOS: isIOS,
      credentialState: (id) async {
        log.add('state:$id');
        if (stateError != null) throw stateError;
        return state;
      },
      requestCode: () async {
        log.add('code');
        if (codeError != null) throw codeError;
        return 'c1';
      },
      revokeOnServer: (code) async {
        log.add('revoke:$code');
        if (serverError != null) throw serverError;
        await serverGate;
      },
    );
  }
}

class _FakeRemote extends AuthRemoteDatasource {
  _FakeRemote({required this.apple});

  final bool apple;

  @override
  bool isAppleAccount() => apple;

  @override
  String? appleUserId() => apple ? _appleUserId : null;
}

void main() {
  late _Calls calls;
  setUp(() => calls = _Calls());

  group('AppleAccessDatasource.revoke', () {
    test('asks Apple for a fresh code and revokes it on the server', () async {
      expect(await calls.datasource().revoke(appleUserId: _appleUserId), isTrue);
      expect(calls.log, ['state:$_appleUserId', 'code', 'revoke:c1']);
    });

    test('off iOS nothing is requested, the user has to do it', () async {
      expect(await calls.datasource(isIOS: false).revoke(appleUserId: _appleUserId), isFalse);
      expect(calls.log, isEmpty);
    });

    test('already revoked: done, without showing the Apple sheet', () async {
      final ds = calls.datasource(state: CredentialState.revoked);
      expect(await ds.revoke(appleUserId: _appleUserId), isTrue);
      expect(calls.log, ['state:$_appleUserId']);
    });

    test('another Apple Account on the phone: never authorize Nour on it', () async {
      final ds = calls.datasource(state: CredentialState.notFound);
      expect(await ds.revoke(appleUserId: _appleUserId), isFalse);
      expect(calls.log, ['state:$_appleUserId']);
    });

    test('unknown state or user id: the Apple sheet decides', () async {
      expect(await calls.datasource(stateError: Exception()).revoke(appleUserId: _appleUserId), isTrue);
      expect(await calls.datasource().revoke(), isTrue);
      expect(calls.log, ['state:$_appleUserId', 'code', 'revoke:c1', 'code', 'revoke:c1']);
    });

    test('a dismissed Apple sheet never throws', () async {
      final ds = calls.datasource(
        codeError: const SignInWithAppleAuthorizationException(
          code: AuthorizationErrorCode.canceled,
          message: 'canceled',
        ),
      );
      expect(await ds.revoke(appleUserId: _appleUserId), isFalse);
      expect(calls.log, ['state:$_appleUserId', 'code']);
    });

    test('a server error never throws', () async {
      final ds = calls.datasource(
        serverError: const FunctionException(status: 502, details: {'error': 'apple_unreachable'}),
      );
      expect(await ds.revoke(appleUserId: _appleUserId), isFalse);
    });

    testWidgets('a server that never answers does not hold the deletion', (tester) async {
      bool? result;
      unawaited(calls
          .datasource(serverGate: Completer<void>().future)
          .revoke(appleUserId: _appleUserId)
          .then((r) => result = r));
      await tester.pump(const Duration(seconds: 14));
      expect(result, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(result, isFalse);
    });
  });

  group('AuthRepo.revokeAppleAccess', () {
    AuthRepo repo({required bool apple}) => AuthRepo(
          localDatasource: AuthLocalDatasource(),
          remoteDatasource: _FakeRemote(apple: apple),
          appleAccessDatasource: calls.datasource(),
        );

    test('anonymous, email and Google accounts never see Apple', () async {
      expect(await repo(apple: false).revokeAppleAccess(), isTrue);
      expect(calls.log, isEmpty);
    });

    test('Apple accounts are revoked with their linked Apple id', () async {
      expect(await repo(apple: true).revokeAppleAccess(), isTrue);
      expect(calls.log, ['state:$_appleUserId', 'code', 'revoke:c1']);
    });
  });
}

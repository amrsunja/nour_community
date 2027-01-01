import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/local/database/secure_storage/secure_storage_services.dart';
import 'package:nour/src/features/auth/data/auth_repo.dart';
import 'package:nour/src/features/auth/data/datasrouces/apple_access_datasource.dart';
import 'package:nour/src/features/auth/data/datasrouces/auth_local_datasource.dart';
import 'package:nour/src/features/auth/data/datasrouces/auth_remote_datasource.dart';

class _MemoryStorage implements SecureStorageServices {
  final data = <String, String>{};
  bool broken = false;

  @override
  Future<String?> readData(String key) async {
    if (broken) throw StateError('keychain');
    return data[key];
  }

  @override
  Future<void> writeData(String key, String? value) async {
    if (broken) throw StateError('keychain');
    value == null ? data.remove(key) : data[key] = value;
  }
}

/// Apple + Supabase: [appleName] is what the Apple sheet returns.
class _FakeRemote extends AuthRemoteDatasource {
  String? appleName = 'Amina Diallo';
  String appleId = 'apple-1';
  bool connectFails = false;
  bool saveFails = false;
  String? connectedId;
  String? savedName;

  @override
  Future<AppleSignInCredential> requestAppleCredential() async => (
        idToken: 't',
        rawNonce: 'n',
        email: 'a@example.com',
        appleUserId: appleId,
        name: appleName,
      );

  @override
  Future<void> connectApple(AppleSignInCredential credential) async {
    if (connectFails) {
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.authAppleFailed);
    }
    connectedId = credential.appleUserId;
  }

  @override
  Future<bool> saveAccountName(String? name) async {
    if (saveFails) return false;
    savedName ??= name;
    return true;
  }

  @override
  Future<void> deleteUser() async {}

  @override
  String? appleUserId() => connectedId;

  @override
  String? currentAccountName() => savedName;
}

void main() {
  late _MemoryStorage storage;
  late _FakeRemote remote;
  late AuthRepo repo;

  setUp(() {
    storage = _MemoryStorage();
    remote = _FakeRemote();
    repo = AuthRepo(
      localDatasource: AuthLocalDatasource(storage: storage),
      remoteDatasource: remote,
      appleAccessDatasource: AppleAccessDatasource(isIOS: false),
    );
  });

  test('first sign in: the name is saved and nothing stays on the phone', () async {
    expect((await repo.signInWithApple()).isSuccess(), isTrue);
    expect(await repo.resolveAccountName(), 'Amina Diallo');
    expect(remote.savedName, 'Amina Diallo');
    expect(storage.data, isEmpty);
  });

  test('first sign in fails: the retry still gets the name', () async {
    remote.connectFails = true;
    expect((await repo.signInWithApple()).isSuccess(), isFalse);

    // Apple sends no name the second time.
    remote
      ..connectFails = false
      ..appleName = null;
    expect((await repo.signInWithApple()).isSuccess(), isTrue);
    expect(await repo.resolveAccountName(), 'Amina Diallo');
    expect(storage.data, isEmpty);
  });

  test('saving fails: still used now, and saved at the next launch', () async {
    remote.saveFails = true;
    await repo.signInWithApple();
    expect(await repo.resolveAccountName(), 'Amina Diallo');
    expect(remote.savedName, isNull);

    remote.saveFails = false;
    await repo.resolveAccountName();
    expect(remote.savedName, 'Amina Diallo');
    expect(storage.data, isEmpty);
  });

  test('a waiting name never goes to another Apple account', () async {
    remote.connectFails = true;
    await repo.signInWithApple();

    remote
      ..connectFails = false
      ..appleName = null
      ..appleId = 'apple-2';
    await repo.signInWithApple();
    expect(await repo.resolveAccountName(), isNull);
  });

  test('account deletion erases a waiting name', () async {
    remote.saveFails = true;
    await repo.signInWithApple();
    expect(storage.data, isNotEmpty);
    await repo.deleteUser();
    expect(storage.data, isEmpty);
  });

  test('a broken keychain blocks neither the sign in nor the name', () async {
    storage.broken = true;
    expect((await repo.signInWithApple()).isSuccess(), isTrue);
    expect(await repo.resolveAccountName(), 'Amina Diallo');
  });
}

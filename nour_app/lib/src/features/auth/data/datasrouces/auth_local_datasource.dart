import 'dart:convert';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/local/database/secure_storage/secure_storage_config.dart';
import 'package:nour/src/core/local/database/secure_storage/secure_storage_services.dart';
import 'package:nour/src/core/utils/talker/talker.dart';

final authLocalDataProvider = Provider(
  (ref) => AuthLocalDatasource(),
);

class AuthLocalDatasource {
  final SecureStorageServices _storage;

  AuthLocalDatasource({SecureStorageServices? storage})
      : _storage = storage ?? SecureStorageServicesImpl();

  Future<String?> getAccessToken() async {
    throw UnimplementedError();
  }

  Future<String?> getRefreshToken() async {
    throw UnimplementedError();
  }

  /// Keeps the name Apple sends only once until the server has it. Bound to
  /// [appleUserId] so it can never land on someone else's account.
  ///
  /// Like the two methods below, NEVER throws: storage must not block a login.
  Future<void> savePendingAppleName({
    required String appleUserId,
    required String name,
  }) =>
      _write(json.encode({'id': appleUserId, 'name': name}));

  /// The name waiting for [appleUserId], if any.
  Future<String?> pendingAppleName(String appleUserId) async {
    try {
      final raw = await _storage.readData(SecureStorageConfig.pendingAppleNameKey);
      if (raw == null) return null;
      final data = json.decode(raw);
      if (data is! Map || data['id'] != appleUserId) return null;
      final name = data['name'];
      return name is String ? name : null;
    } catch (e) {
      talker.warning('pendingAppleName read failed: ${e.runtimeType}');
      return null;
    }
  }

  Future<void> clearPendingAppleName() => _write(null);

  Future<void> _write(String? value) async {
    try {
      await _storage.writeData(SecureStorageConfig.pendingAppleNameKey, value);
    } catch (e) {
      talker.warning('pendingAppleName write failed: ${e.runtimeType}');
    }
  }
}

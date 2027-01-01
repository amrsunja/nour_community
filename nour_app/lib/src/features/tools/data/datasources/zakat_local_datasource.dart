import 'dart:convert';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/zakat_nisab_model.dart';

final zakatLocalDataProvider = Provider((ref) => ZakatLocalDatasource());

/// Last Nisab table received, so the calculator still measures against a real
/// threshold offline (public market data, nothing personal).
class ZakatLocalDatasource {
  static const _key = 'zakat_nisab_cache';

  Future<ZakatNisabModel?> read() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return null;
      return ZakatNisabModel.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (e) {
      talker.warning('zakat nisab cache unreadable: $e');
      return null;
    }
  }

  Future<void> write(ZakatNisabModel model) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(model.toJson()));
    } catch (e) {
      talker.warning('zakat nisab cache write failed: $e');
    }
  }
}

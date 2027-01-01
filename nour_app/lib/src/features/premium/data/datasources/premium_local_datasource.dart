import 'dart:convert';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/local/database/sqlite/sqlite_config.dart';
import 'package:nour/src/core/local/database/sqlite/sqlite_services.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/premium_status_model.dart';

final premiumLocalDataProvider = Provider(
  (ref) => PremiumLocalDatasource(services: ref.read(sqliteServicesProvider)),
);

/// Device-local Premium data in the SQLCipher `settings` row:
///   * display cache {userId, isPremium, source, expiresAt, fetchedAt} (R4.8)
///   * home banner dismissal time (04 §6)
///   * one-time notices already shown (reciter fallback, family ended…)
/// and, in SharedPreferences, the Premium reciter picked during onboarding
/// (the "reciter wish", applied once the server confirms Premium).
/// Never authoritative for anything the server stores or computes.
class PremiumLocalDatasource {
  PremiumLocalDatasource({required this.services});

  final SQLiteServices services;

  Future<Map<String, Object?>?> _row() async {
    await services.initDatabase();
    final rows = await services.db.query(
      SQLiteConfig.settingsTableName,
      columns: [
        SQLiteConfig.premiumCacheKey,
        SQLiteConfig.premiumBannerDismissedAtKey,
        SQLiteConfig.premiumNoticesKey,
      ],
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _update(Map<String, Object?> values) async {
    await services.initDatabase();
    await services.db.update(SQLiteConfig.settingsTableName, values, where: 'id = ?', whereArgs: [1]);
  }

  Future<CachedPremiumStatus?> readCache() async {
    try {
      final raw = (await _row())?[SQLiteConfig.premiumCacheKey] as String?;
      if (raw == null) return null;
      return CachedPremiumStatus.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (e, st) {
      talker.handle(e, st, 'premium_cache_read');
      return null;
    }
  }

  Future<void> writeCache(PremiumStatusModel status, {required String userId}) async {
    try {
      await _update({
        SQLiteConfig.premiumCacheKey: jsonEncode(status.toCacheJson(userId: userId, fetchedAt: DateTime.now())),
      });
    } catch (e, st) {
      talker.handle(e, st, 'premium_cache_write');
    }
  }

  Future<void> clearCache() async {
    try {
      await _update({SQLiteConfig.premiumCacheKey: null});
    } catch (_) {}
  }

  Future<DateTime?> bannerDismissedAt() async {
    try {
      final raw = (await _row())?[SQLiteConfig.premiumBannerDismissedAtKey] as String?;
      return raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> setBannerDismissedAt(DateTime at) async {
    try {
      await _update({SQLiteConfig.premiumBannerDismissedAtKey: at.toUtc().toIso8601String()});
    } catch (e, st) {
      talker.handle(e, st, 'premium_banner_dismiss');
    }
  }

  Future<Map<String, dynamic>> _notices() async {
    try {
      final raw = (await _row())?[SQLiteConfig.premiumNoticesKey] as String?;
      if (raw == null) return {};
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  /// One-time notices: [key] identifies the notice (e.g. `reciter_fallback`,
  /// `family_ended:<groupId>`).
  Future<bool> wasNoticeShown(String key) async => (await _notices()).containsKey(key);

  Future<void> markNoticeShown(String key) async {
    try {
      final notices = await _notices();
      notices[key] = DateTime.now().toUtc().toIso8601String();
      await _update({SQLiteConfig.premiumNoticesKey: jsonEncode(notices)});
    } catch (e, st) {
      talker.handle(e, st, 'premium_notice');
    }
  }

  Future<void> clearNotices() async {
    try {
      await _update({SQLiteConfig.premiumNoticesKey: null});
    } catch (_) {}
  }

  static const _reciterWishKey = 'premium_reciter_wish';

  /// Name of the Premium reciter the user picked but hasn't unlocked yet.
  /// A UX hint only: it grants nothing (the gate and playback still ask
  /// isPremium, and Premium itself is decided by the server).
  Future<String?> readReciterWish() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_reciterWishKey);
  }

  Future<void> writeReciterWish(String? name) async {
    final prefs = await SharedPreferences.getInstance();
    name == null ? await prefs.remove(_reciterWishKey) : await prefs.setString(_reciterWishKey, name);
  }
}

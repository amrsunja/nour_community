import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'family_code.dart';

final pendingFamilyInviteProvider = Provider((ref) => PendingFamilyInviteStore());

/// A family code kept across onboarding / sign-in (docs/v2_premium/05 §6.4).
///
/// Holds ONLY the normalized code and when it was saved (no names, no ids).
/// In memory + SharedPreferences, TTL 48 h (an invite's own lifetime).
class PendingFamilyInvite {
  const PendingFamilyInvite({required this.code, required this.savedAt});

  final String code;
  final DateTime savedAt;

  static const ttl = Duration(hours: 48);

  bool get isExpired => DateTime.now().difference(savedAt) > ttl;
}

class PendingFamilyInviteStore {
  static const _codeKey = 'pending_family_invite_code';
  static const _savedAtKey = 'pending_family_invite_saved_at';

  PendingFamilyInvite? _memory;

  Future<void> save(String rawCode) async {
    final code = FamilyCode.parse(rawCode);
    if (code == null) return;
    _memory = PendingFamilyInvite(code: code, savedAt: DateTime.now());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_codeKey, code);
    await prefs.setString(_savedAtKey, _memory!.savedAt.toIso8601String());
  }

  Future<PendingFamilyInvite?> read() async {
    var invite = _memory;
    if (invite == null) {
      final prefs = await SharedPreferences.getInstance();
      final code = FamilyCode.parse(prefs.getString(_codeKey));
      final savedAt = DateTime.tryParse(prefs.getString(_savedAtKey) ?? '');
      if (code != null && savedAt != null) {
        invite = PendingFamilyInvite(code: code, savedAt: savedAt);
      }
    }
    if (invite == null) return null;
    if (invite.isExpired) {
      await clear();
      return null;
    }
    _memory = invite;
    return invite;
  }

  Future<bool> get hasPending async => (await read()) != null;

  /// Reads and clears in one go.
  Future<PendingFamilyInvite?> consume() async {
    final invite = await read();
    if (invite != null) await clear();
    return invite;
  }

  Future<void> clear() async {
    _memory = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_codeKey);
    await prefs.remove(_savedAtKey);
  }
}

/// Family invitation codes (docs/v2_premium/05 §3).
///
/// Same alphabet and regex as the SQL side (`fn_family_normalize_code` /
/// `fn_family_code_is_valid`): 31 symbols without the ambiguous 0/O/1/I/L,
/// length 6, displayed as `K7Q-2MX`. Codes are untrusted input (R4.6): always
/// [normalize] + [isValid] before any network call.
abstract final class FamilyCode {
  static const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const length = 6;
  static final _valid = RegExp(r'^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$');
  static final _strip = RegExp(r'[^A-Z0-9]');

  /// Canonical web host used in invite links and QR codes.
  static const linkHost = 'nour-community.com';

  /// Uppercase, keep `[A-Z0-9]` only: `k7q-2mx` → `K7Q2MX`.
  static String normalize(String? input) =>
      (input ?? '').toUpperCase().replaceAll(_strip, '');

  static bool isValid(String? code) => code != null && _valid.hasMatch(code);

  /// Normalized code when valid, else null.
  static String? parse(String? input) {
    final code = normalize(input);
    return isValid(code) ? code : null;
  }

  /// `K7Q2MX` → `K7Q-2MX` (input is normalized first).
  static String format(String code) {
    final c = normalize(code);
    if (c.length != length) return c;
    return '${c.substring(0, 3)}-${c.substring(3)}';
  }

  /// `https://nour-community.com/f/K7Q2MX`
  static Uri link(String code) => Uri.https(linkHost, '/f/${normalize(code)}');

  /// Accepts a raw code, a formatted code, or an invite URL
  /// (`https://nour-community.com/f/K7Q2MX`, `…/family/join?code=`). Used by
  /// the in-app scanner. Returns null for anything else.
  static String? fromScan(String raw) {
    final value = raw.trim();
    final uri = Uri.tryParse(value);
    if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
      final host = uri.host.toLowerCase();
      if (host != linkHost && host != 'www.$linkHost') return null;
      final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segs.length == 2 && segs.first == 'f') return parse(segs[1]);
      if (segs.length == 2 && segs.first == 'family' && segs[1] == 'join') {
        return parse(uri.queryParameters['code']);
      }
      return null;
    }
    if (value.length > 12) return null;
    return parse(value);
  }
}

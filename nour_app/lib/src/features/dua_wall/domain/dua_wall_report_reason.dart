/// Reasons accepted by fn_dua_wall_report (server check constraint).
enum DuaWallReportReason {
  inappropriate('inappropriate'),
  offensive('offensive'),
  spam('spam'),
  other('other');

  const DuaWallReportReason(this.value);

  final String value;

  static DuaWallReportReason fromValue(String? v) =>
      values.firstWhere((r) => r.value == v, orElse: () => DuaWallReportReason.other);
}

/// A dua is between 3 and 280 characters once trimmed, counted like
/// Postgres `char_length` (code points).
abstract final class DuaWallRules {
  static const minLength = 3;
  static const maxLength = 280;

  static int lengthOf(String text) => text.trim().runes.length;

  static bool isValid(String text) {
    final n = lengthOf(text);
    return n >= minLength && n <= maxLength;
  }
}

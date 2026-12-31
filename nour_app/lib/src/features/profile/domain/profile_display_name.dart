import 'package:nour/src/core/locale/l10n.dart';

/// Name shown for the current user. Only an anonymous session is a "guest":
/// a connected account can have no name, because Apple may not share it.
String profileDisplayName(
  AppLocale l10n, {
  required String? name,
  required bool isAnonymous,
}) {
  final trimmed = name?.trim() ?? '';
  if (trimmed.isNotEmpty) return trimmed;
  return isAnonymous ? l10n.profile_guest : l10n.profile_my_account;
}

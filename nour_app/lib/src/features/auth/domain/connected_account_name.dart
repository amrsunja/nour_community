/// Longest name kept from a connected account.
const _kMaxNameLength = 80;

/// Joins and cleans the name [parts] received from Apple / Google. They come
/// from the device, not from the signed id-token, so they are sanitized before
/// being stored. Returns null when nothing usable is left.
String? cleanAccountName(Iterable<String?> parts) {
  final name = parts
      .whereType<String>()
      .join(' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
      .trim();
  // Some providers put the email in the name claim: never show it as a name.
  if (name.isEmpty || name.contains('@')) return null;
  return String.fromCharCodes(name.runes.take(_kMaxNameLength)).trim();
}

/// Name shared by the connected account: the user metadata first (where the
/// app saves the Apple name), then the data of each linked identity.
String? connectedAccountName({
  required Map<String, dynamic>? userMetadata,
  Iterable<Map<String, dynamic>?> identitiesData = const [],
}) {
  for (final data in [userMetadata, ...identitiesData]) {
    for (final key in const ['full_name', 'name']) {
      final value = data?[key];
      final name = value is String ? cleanAccountName([value]) : null;
      if (name != null) return name;
    }
  }
  return null;
}

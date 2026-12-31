import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/locale/gen/app_localizations_en.dart';
import 'package:nour/src/features/profile/domain/profile_display_name.dart';

void main() {
  final l10n = AppLocalizationsEn();

  test('the name always wins', () {
    expect(profileDisplayName(l10n, name: ' Amina ', isAnonymous: true), 'Amina');
    expect(profileDisplayName(l10n, name: 'Amina', isAnonymous: false), 'Amina');
  });

  test('only an anonymous session is a guest', () {
    expect(profileDisplayName(l10n, name: null, isAnonymous: true), 'Guest');
    expect(profileDisplayName(l10n, name: null, isAnonymous: false), 'My account');
    expect(profileDisplayName(l10n, name: ' ', isAnonymous: false), 'My account');
  });
}

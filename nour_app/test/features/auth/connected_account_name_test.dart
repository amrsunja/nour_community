import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/auth/domain/connected_account_name.dart';

void main() {
  group('cleanAccountName', () {
    test('joins the Apple given and family names', () {
      expect(cleanAccountName(['Yassine', 'El Amri']), 'Yassine El Amri');
      expect(cleanAccountName(['Yassine', null]), 'Yassine');
      expect(cleanAccountName([null, 'El Amri']), 'El Amri');
    });

    test('returns null when Apple sends no name (not the first sign in)', () {
      expect(cleanAccountName([null, null]), isNull);
      expect(cleanAccountName(['', '  ']), isNull);
    });

    test('cleans spaces and control characters, rejects emails', () {
      expect(cleanAccountName(['  Amina \n', '\u0000Diallo ']), 'Amina Diallo');
      expect(cleanAccountName(['amina@example.com']), isNull);
    });

    test('caps the length', () {
      expect(cleanAccountName(['ي' * 200])!.length, 80);
    });
  });

  group('connectedAccountName', () {
    test('prefers the user metadata over the identities', () {
      expect(
        connectedAccountName(
          userMetadata: {'full_name': 'Amina'},
          identitiesData: [
            {'full_name': 'Other'},
          ],
        ),
        'Amina',
      );
    });

    test('falls back to the linked Google identity', () {
      expect(
        connectedAccountName(
          userMetadata: {'full_name': '', 'email': 'a@example.com'},
          identitiesData: [
            null,
            {'name': 'Amina Diallo'},
          ],
        ),
        'Amina Diallo',
      );
    });

    test('is null when nothing was shared', () {
      expect(connectedAccountName(userMetadata: null), isNull);
      expect(connectedAccountName(userMetadata: {'name': 42}), isNull);
    });
  });
}

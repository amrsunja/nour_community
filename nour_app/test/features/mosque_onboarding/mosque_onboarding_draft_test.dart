import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/mosque_onboarding/data/models/mosque_onboarding_draft.dart';
import 'package:nour/src/features/mosques/data/models/mosque_enums.dart';

/// Same cases as the SQL side (fn_is_valid_siren / fn_register_mosque),
/// see backend/supabase/tests/mosque_registration_country.test.sql.
void main() {
  group('isValidSiren', () {
    test('accepts 9 digits with a valid Luhn check digit', () {
      expect(MosqueOnboardingDraft.isValidSiren('123456782'), isTrue);
      expect(MosqueOnboardingDraft.isValidSiren('443061841'), isTrue);
      expect(MosqueOnboardingDraft.isValidSiren(' 732829320 '), isTrue);
    });

    test('rejects made-up or malformed numbers', () {
      expect(MosqueOnboardingDraft.isValidSiren('384719288'), isFalse);
      expect(MosqueOnboardingDraft.isValidSiren('12345678'), isFalse);
      expect(MosqueOnboardingDraft.isValidSiren('1234567820'), isFalse);
      expect(MosqueOnboardingDraft.isValidSiren('12345678A'), isFalse);
      expect(MosqueOnboardingDraft.isValidSiren(''), isFalse);
    });
  });

  group('isValidRegistrationNumber', () {
    test('accepts free formats', () {
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('RC/DKR 2019.B-123'), isTrue);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('  rc dkr   2019  '), isTrue);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('987654321'), isTrue);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('1' * 50), isTrue);
    });

    test('rejects empty, too short, too long or unexpected characters', () {
      expect(MosqueOnboardingDraft.isValidRegistrationNumber(''), isFalse);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('   '), isFalse);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('A-1'), isFalse);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('1' * 51), isFalse);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('<script>'), isFalse);
      expect(MosqueOnboardingDraft.isValidRegistrationNumber('-123'), isFalse);
    });

    test('normalize trims and collapses inner spaces', () {
      expect(MosqueOnboardingDraft.normalizeRegistrationNumber('  RC   DKR \t 2019 '), 'RC DKR 2019');
    });
  });

  group('isRegisterValid', () {
    const french = MosqueOnboardingDraft(
      countryCode: 'FR',
      legalName: 'Mosquée de Paris',
      legalStatus: MosqueLegalStatus.association1905,
      rna: 'W751123456',
      siren: '123456782',
    );

    test('France needs a valid SIREN and, for 1901/1905, an RNA', () {
      expect(french.isRegisterValid, isTrue);
      expect(french.copyWith(siren: '384719288').isRegisterValid, isFalse);
      expect(french.copyWith(rna: '').isRegisterValid, isFalse);
      expect(french.copyWith(legalStatus: MosqueLegalStatus.other, rna: '').isRegisterValid, isTrue);
    });

    test('a draft without country (before the country step existed) is French', () {
      const legacy = MosqueOnboardingDraft(legalName: 'Mosquée', legalStatus: MosqueLegalStatus.other);
      expect(legacy.usesFrenchRegistry, isTrue);
      expect(legacy.isRegisterValid, isFalse);
    });

    test('abroad needs the registration number only', () {
      const abroad = MosqueOnboardingDraft(countryCode: 'SN', legalName: 'Mosquée de Dakar');
      expect(abroad.usesFrenchRegistry, isFalse);
      expect(abroad.isRnaRequired, isFalse);
      expect(abroad.isRegisterValid, isFalse);
      expect(abroad.copyWith(registrationNumber: 'RC/DKR 2019.B-123').isRegisterValid, isTrue);
      // French fields are irrelevant abroad.
      expect(abroad.copyWith(siren: '123456782').isRegisterValid, isFalse);
    });

    test('registration number survives the local draft round trip', () {
      const abroad = MosqueOnboardingDraft(countryCode: 'SN', legalName: 'X', registrationNumber: 'RC-1');
      expect(MosqueOnboardingDraft.decode(abroad.encode()), abroad);
    });
  });
}

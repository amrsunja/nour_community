import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/family/domain/family_code.dart';

/// Same cases as the SQL side (fn_family_normalize_code / fn_family_code_is_valid).
void main() {
  group('normalize', () {
    test('uppercases and strips everything but [A-Z0-9]', () {
      expect(FamilyCode.normalize('k7q-2mx'), 'K7Q2MX');
      expect(FamilyCode.normalize(' K7Q 2MX '), 'K7Q2MX');
      expect(FamilyCode.normalize('k7q_2mx!'), 'K7Q2MX');
      expect(FamilyCode.normalize(null), '');
      expect(FamilyCode.normalize(''), '');
    });
  });

  group('isValid', () {
    test('valid codes', () {
      expect(FamilyCode.isValid('K7Q2MX'), isTrue);
      expect(FamilyCode.isValid('ABCDEF'), isTrue);
      expect(FamilyCode.isValid('234567'), isTrue);
    });

    test('ambiguous chars 0 O 1 I L are invalid', () {
      for (final c in ['0', 'O', '1', 'I', 'L']) {
        expect(FamilyCode.isValid('K7Q2M$c'), isFalse, reason: c);
      }
      expect(FamilyCode.isValid('0O1IL2'), isFalse);
    });

    test('length 6 only', () {
      expect(FamilyCode.isValid('K7Q2M'), isFalse);
      expect(FamilyCode.isValid('K7Q2MXA'), isFalse);
      expect(FamilyCode.isValid(''), isFalse);
      expect(FamilyCode.isValid(null), isFalse);
    });

    test('isValid does not normalize (lowercase / dashes are invalid as-is)', () {
      expect(FamilyCode.isValid('k7q2mx'), isFalse);
      expect(FamilyCode.isValid('K7Q-2MX'), isFalse);
    });
  });

  group('parse', () {
    test('normalizes then validates', () {
      expect(FamilyCode.parse('k7q-2mx'), 'K7Q2MX');
      expect(FamilyCode.parse('0O1IL2'), isNull);
      expect(FamilyCode.parse('k7q-2m'), isNull);
      expect(FamilyCode.parse(null), isNull);
    });
  });

  group('format', () {
    test('K7Q2MX → K7Q-2MX', () {
      expect(FamilyCode.format('K7Q2MX'), 'K7Q-2MX');
      expect(FamilyCode.format('k7q2mx'), 'K7Q-2MX');
      expect(FamilyCode.format('K7Q-2MX'), 'K7Q-2MX');
    });

    test('wrong length is returned normalized, unformatted', () {
      expect(FamilyCode.format('k7q2m'), 'K7Q2M');
    });
  });

  group('link', () {
    test('canonical invite URL', () {
      expect(FamilyCode.link('k7q-2mx').toString(), 'https://nour-community.com/f/K7Q2MX');
    });
  });

  group('fromScan', () {
    test('raw and formatted codes', () {
      expect(FamilyCode.fromScan('K7Q2MX'), 'K7Q2MX');
      expect(FamilyCode.fromScan('k7q-2mx'), 'K7Q2MX');
      expect(FamilyCode.fromScan('  K7Q-2MX \n'), 'K7Q2MX');
    });

    test('invite URLs on our hosts', () {
      expect(FamilyCode.fromScan('https://nour-community.com/f/K7Q2MX'), 'K7Q2MX');
      expect(FamilyCode.fromScan('https://www.nour-community.com/f/k7q-2mx'), 'K7Q2MX');
      expect(FamilyCode.fromScan('https://nour-community.com/family/join?code=K7Q2MX'), 'K7Q2MX');
    });

    test('URLs on other hosts are rejected', () {
      expect(FamilyCode.fromScan('https://evil.com/f/K7Q2MX'), isNull);
      expect(FamilyCode.fromScan('https://nour-community.com.evil.com/f/K7Q2MX'), isNull);
      expect(FamilyCode.fromScan('https://evil.com/family/join?code=K7Q2MX'), isNull);
    });

    test('other paths on our host are rejected', () {
      expect(FamilyCode.fromScan('https://nour-community.com/premium'), isNull);
      expect(FamilyCode.fromScan('https://nour-community.com/f/K7Q2MX/x'), isNull);
    });

    test('invalid codes and long text are rejected', () {
      expect(FamilyCode.fromScan('https://nour-community.com/f/0O1IL2'), isNull);
      expect(FamilyCode.fromScan('0O1IL2'), isNull);
      expect(FamilyCode.fromScan('hello K7Q2MX world'), isNull);
      expect(FamilyCode.fromScan(''), isNull);
    });
  });
}

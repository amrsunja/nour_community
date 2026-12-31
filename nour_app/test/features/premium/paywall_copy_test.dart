import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/premium/data/models/paywall_copy_model.dart';

/// RevenueCat hands metadata over the platform channel as untyped maps.
Map<Object?, Object?> _metadata() => <Object?, Object?>{
      'screens': <Object?, Object?>{
        'default': <Object?, Object?>{
          'title': <Object?, Object?>{'en': 'Your practice, without limits.', 'fr': 'Votre pratique, sans limites.'},
          'benefits': <Object?>[
            <Object?, Object?>{
              'title': <Object?, Object?>{'en': 'Dua Wall', 'fr': 'Mur des douas'},
              'subtitle': <Object?, Object?>{'en': 'Ask and make duas', 'fr': 'Demandez des douas'},
            },
            <Object?, Object?>{
              'title': <Object?, Object?>{'en': 'Premium reciters', 'fr': 'Récitateurs Premium'},
              'subtitle': <Object?, Object?>{'en': 'Full audio personalisation'},
            },
          ],
        },
      },
      'cta_trial': <Object?, Object?>{'en': 'Start {days}-day free trial'},
      'packages': <Object?, Object?>{
        r'$rc_annual': <Object?, Object?>{
          'name': <Object?, Object?>{'en': 'Yearly', 'pt_BR': 'Anual'},
          'badge': <Object?, Object?>{'en': 'Save {percent}%'},
        },
        'family_annual': <Object?, Object?>{
          'chip': <Object?, Object?>{'en': '{count} members'},
          'members': 6,
        },
      },
    };

void main() {
  group('PaywallCopyModel.fromMetadata', () {
    test('parses untyped platform-channel maps', () {
      final copy = PaywallCopyModel.fromMetadata(_metadata());
      expect(copy.screens['default']?.title?.resolve('fr'), 'Votre pratique, sans limites.');
      expect(copy.packages[r'$rc_annual']?.name?.resolve('en'), 'Yearly');
      expect(copy.packages['family_annual']?.members, 6);
    });

    test('malformed or missing metadata → empty copy, never throws', () {
      expect(PaywallCopyModel.fromMetadata(null), PaywallCopyModel.empty);
      expect(PaywallCopyModel.fromMetadata('oops'), PaywallCopyModel.empty);
      final copy = PaywallCopyModel.fromMetadata(<Object?, Object?>{
        'screens': 'not a map',
        'cta': 42,
        'packages': <Object?, Object?>{
          r'$rc_annual': <Object?, Object?>{'name': <Object?, Object?>{'en': '   '}, 'members': -1},
        },
      });
      expect(copy.screens, isEmpty);
      expect(copy.cta, isNull);
      expect(copy.packages[r'$rc_annual']?.name, isNull);
      expect(copy.packages[r'$rc_annual']?.members, isNull);
    });
  });

  group('LocalizedText', () {
    const text = LocalizedText({'en': 'Yearly', 'pt_BR': 'Anual', 'fr': 'Annuel'});

    test('exact locale, then language, never another language', () {
      expect(text.resolve('pt_BR'), 'Anual');
      expect(text.resolve('pt-BR'), 'Anual');
      expect(text.resolve('fr_CA'), 'Annuel');
      expect(text.resolve('ar'), isNull); // → ARB, not English
    });

    test('fills placeholders, null when one has no value', () {
      const badge = LocalizedText({'en': 'Save {percent}%'});
      expect(badge.format('en', {'percent': '54'}), 'Save 54%');
      expect(badge.format('en', {'percent': null}), isNull);
      expect(badge.format('en'), isNull);
    });
  });

  group('PaywallScreenCopy.benefitsIn', () {
    final screen = PaywallCopyModel.fromMetadata(_metadata()).screens['default']!;

    test('all rows in the language → rows', () {
      expect(screen.benefitsIn('en'), [
        (title: 'Dua Wall', subtitle: 'Ask and make duas'),
        (title: 'Premium reciters', subtitle: 'Full audio personalisation'),
      ]);
    });

    test('one row missing the language → null (ARB list, no mixed languages)', () {
      expect(screen.benefitsIn('fr'), isNull);
    });
  });
}

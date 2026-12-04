import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/features/family/data/datasources/family_remote_datasource.dart';
import 'package:nour/src/features/premium/data/datasources/revenuecat_datasource.dart';
import 'package:nour/src/features/premium/data/models/paywall_package_model.dart';
import 'package:nour/src/features/premium/data/models/premium_status_model.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

PaywallPackageModel _pkg(PaywallPackageKind kind, double price, {bool trial = false, bool eligible = true, String? intro}) =>
    PaywallPackageModel(
      id: kind.name,
      kind: kind,
      productId: kind.name,
      priceString: '€$price',
      price: price,
      currencyCode: 'EUR',
      period: kind == PaywallPackageKind.monthly ? BillingPeriod.month : BillingPeriod.year,
      hasFreeTrial: trial,
      introPriceString: intro,
      trialEligible: eligible,
    );

void main() {
  group('PremiumStatusModel', () {
    final now = DateTime.utc(2026, 11, 6, 12);

    test('active only before expiry (server-corrected clock)', () {
      final s = PremiumStatusModel(isPremium: true, source: PremiumSource.own, expiresAt: now.add(const Duration(minutes: 1)));
      expect(s.isActiveAt(now), isTrue);
      expect(s.isActiveAt(now.add(const Duration(minutes: 2))), isFalse);
    });

    test('null expiry (non-expiring / infinity) stays active', () {
      final s = PremiumStatusModel.fromJson({'is_premium': true, 'source': 'own', 'expires_at': 'infinity'});
      expect(s.expiresAt, isNull);
      expect(s.isActiveAt(now), isTrue);
    });

    test('server says free → never active, whatever the expiry', () {
      final s = PremiumStatusModel(isPremium: false, expiresAt: now.add(const Duration(days: 30)));
      expect(s.isActiveAt(now), isFalse);
    });

    test('fromJson maps fn_my_premium_status columns', () {
      final s = PremiumStatusModel.fromJson({
        'is_premium': true,
        'source': 'family',
        'expires_at': '2026-12-01T10:00:00+00:00',
        'plan': 'family_annual',
        'is_family_owner': false,
        'family_group_id': 'g1',
        'family_owner_name': 'Karim',
        'will_renew': null,
        'in_grace_period': false,
        'billing_issue': false,
        'is_trial': false,
        'server_now': '2026-11-06T12:00:00+00:00',
      });
      expect(s.source, PremiumSource.family);
      expect(s.isFamilyMember, isTrue);
      expect(s.isFamilyPlan, isTrue);
      expect(s.familyOwnerName, 'Karim');
      expect(s.serverNow, DateTime.utc(2026, 11, 6, 12));
    });

    test('own source wins over family membership for display', () {
      final s = PremiumStatusModel.fromJson({'is_premium': true, 'source': 'own', 'family_group_id': 'g1'});
      expect(s.isInFamily, isTrue);
      expect(s.isFamilyMember, isFalse);
    });
  });

  group('CachedPremiumStatus (offline, R4.8)', () {
    final fetched = DateTime.utc(2026, 11, 1);
    CachedPremiumStatus cache({DateTime? expires}) => CachedPremiumStatus(
          userId: 'u1',
          isPremium: true,
          source: PremiumSource.own,
          expiresAt: expires,
          fetchedAt: fetched,
        );

    test('trusted at most 72 h', () {
      expect(cache().isUsableAt(fetched.add(const Duration(hours: 71)), forUserId: 'u1'), isTrue);
      expect(cache().isUsableAt(fetched.add(const Duration(hours: 73)), forUserId: 'u1'), isFalse);
    });

    test('never beyond expiry', () {
      final c = cache(expires: fetched.add(const Duration(hours: 10)));
      expect(c.isUsableAt(fetched.add(const Duration(hours: 11)), forUserId: 'u1'), isFalse);
    });

    test('never for another user on the same device', () {
      expect(cache().isUsableAt(fetched, forUserId: 'u2'), isFalse);
    });

    test('round trip keeps only the whitelisted fields', () {
      const status = PremiumStatusModel(isPremium: true, source: PremiumSource.own, plan: 'premium_annual', managementUrl: 'x');
      final json = status.toCacheJson(userId: 'u1', fetchedAt: fetched);
      expect(json.keys.toSet(), {'userId', 'isPremium', 'source', 'expiresAt', 'fetchedAt'});
      expect(CachedPremiumStatus.fromJson(json)?.isPremium, isTrue);
    });
  });

  group('Paywall offering', () {
    test('savings % from store prices', () {
      expect(PaywallOfferingModel.savingsPercent(annual: 59.99, monthly: 9.99), 50);
      expect(PaywallOfferingModel.savingsPercent(annual: 120, monthly: 10), isNull);
      expect(PaywallOfferingModel.savingsPercent(annual: null, monthly: 9.99), isNull);
    });

    test('annual pre-selected unless metadata highlights another package', () {
      final packages = [
        _pkg(PaywallPackageKind.monthly, 9.99),
        _pkg(PaywallPackageKind.annual, 59.99),
        _pkg(PaywallPackageKind.familyAnnual, 89.99),
      ];
      expect(PaywallOfferingModel(id: 'default', packages: packages).defaultPackage?.kind, PaywallPackageKind.annual);
      expect(
        PaywallOfferingModel(id: 'default', packages: packages, highlightPackageId: 'monthly').defaultPackage?.kind,
        PaywallPackageKind.monthly,
      );
    });

    test('trial / intro text only when eligible (R4.5)', () {
      expect(_pkg(PaywallPackageKind.annual, 59.99, trial: true).showsTrial, isTrue);
      expect(_pkg(PaywallPackageKind.annual, 59.99, trial: true, eligible: false).showsTrial, isFalse);
      expect(_pkg(PaywallPackageKind.annual, 59.99).showsTrial, isFalse);
      expect(_pkg(PaywallPackageKind.familyAnnual, 89.99, intro: '€69.99', eligible: false).showsIntroPrice, isFalse);
    });
  });

  group('Error mapping', () {
    test('PurchasesErrorCode → ApiErrorKey (03 §7.2)', () {
      ApiErrorKey? key(PurchasesErrorCode c) => RevenueCatDatasource.mapErrorCode(c).messageKey;
      expect(key(PurchasesErrorCode.paymentPendingError), ApiErrorKey.purchasePending);
      expect(key(PurchasesErrorCode.productAlreadyPurchasedError), ApiErrorKey.alreadySubscribed);
      expect(key(PurchasesErrorCode.receiptAlreadyInUseError), ApiErrorKey.purchaseOwnedByOtherAccount);
      expect(key(PurchasesErrorCode.receiptInUseByOtherSubscriberError), ApiErrorKey.purchaseOwnedByOtherAccount);
      expect(key(PurchasesErrorCode.storeProblemError), ApiErrorKey.storeUnavailable);
      expect(key(PurchasesErrorCode.networkError), ApiErrorKey.storeUnavailable);
      expect(key(PurchasesErrorCode.purchaseNotAllowedError), ApiErrorKey.purchasesNotAllowed);
      expect(key(PurchasesErrorCode.unknownError), ApiErrorKey.purchaseFailed);
    });

    test('family server keys → ApiErrorKey (05 §12)', () {
      expect(FamilyRemoteDatasource.keyFor('family_full'), ApiErrorKey.familyFull);
      expect(FamilyRemoteDatasource.keyFor('invite_expired'), ApiErrorKey.inviteExpired);
      expect(FamilyRemoteDatasource.keyFor('too_many_attempts'), ApiErrorKey.tooManyAttempts);
      expect(FamilyRemoteDatasource.keyFor('owner_cannot_leave'), ApiErrorKey.ownerCannotLeave);
      expect(FamilyRemoteDatasource.keyFor('ramadan_not_active'), ApiErrorKey.ramadanNotActive);
      expect(FamilyRemoteDatasource.keyFor('something_new'), ApiErrorKey.familyActionFailed);
    });
  });

  group('PremiumFeature registry', () {
    test('every feature has a paywall context and a gate type', () {
      for (final f in PremiumFeature.values) {
        expect(f.analyticsName, isNotEmpty);
      }
      expect(PremiumFeature.duaWallPost.gate, GateType.hard);
      expect(PremiumFeature.premiumReciter.gate, GateType.soft);
      expect(PaywallContext.fromValue('dua_wall'), PaywallContext.duaWall);
      expect(PaywallContext.fromValue('nonsense'), PaywallContext.deepLink);
    });
  });
}

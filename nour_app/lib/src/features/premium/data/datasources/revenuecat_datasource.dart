import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/utils/env_services.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../models/paywall_copy_model.dart';
import '../models/paywall_package_model.dart';

final revenueCatDataProvider = Provider((ref) => RevenueCatDatasource());

/// Outcome of a store purchase sheet. Errors are thrown as [ServerException].
enum StorePurchaseOutcome { purchased, cancelled }

/// The ONLY place in the app that imports `purchases_flutter` (03 §7.2).
///
/// RevenueCat validates receipts; Supabase decides access. Nothing returned
/// here unlocks anything: a successful purchase only means "ask the server to
/// sync" (02 §1.3). The store data is used to DISPLAY prices and to pick the
/// old product of an Android upgrade.
class RevenueCatDatasource {
  /// Configured with an `appUserID` = Supabase `auth.uid()` (D3). Never
  /// anonymous RevenueCat ids.
  bool _configured = false;
  String? _currentUserId;
  Future<void>? _identifying;

  /// Packages from the last [getOffering], by package identifier.
  final Map<String, Package> _packages = {};

  final _changes = StreamController<void>.broadcast();
  bool _listenerAdded = false;

  /// Fires when RevenueCat's CustomerInfo changes (renewal, purchase on
  /// another device, …). Listeners must ask the SERVER to sync.
  Stream<void> get customerInfoChanges => _changes.stream;

  bool get isConfigured => _configured;

  static Future<void> setupLogging() async {
    try {
      await Purchases.setLogLevel(kDebugMode ? LogLevel.debug : LogLevel.warn);
    } catch (_) {}
  }

  String? get _apiKey {
    final key = Platform.isIOS ? EnvServices.revenueCatAppleKey : EnvServices.revenueCatGoogleKey;
    final prefix = Platform.isIOS ? 'appl_' : 'goog_';
    return key.startsWith(prefix) && key.length > prefix.length ? key : null;
  }

  /// Configure on first call, `logIn` when the Supabase user changed.
  /// Must run AFTER the Supabase session exists (R4.2).
  Future<void> identify(String userId) {
    final running = _identifying;
    if (running != null) return running.then((_) => identify(userId));
    final f = _identify(userId);
    _identifying = f;
    return f.whenComplete(() => _identifying = null);
  }

  Future<void> _identify(String userId) async {
    if (_configured && _currentUserId == userId) return;
    final key = _apiKey;
    if (key == null) {
      talker.warning('RevenueCat key missing: store features disabled');
      return;
    }
    try {
      if (!_configured) {
        final config = PurchasesConfiguration(key)..appUserID = userId;
        await Purchases.configure(config);
        _configured = true;
      } else {
        await Purchases.logIn(userId);
      }
      _currentUserId = userId;
      _packages.clear();
      if (!_listenerAdded) {
        Purchases.addCustomerInfoUpdateListener((_) => _changes.add(null));
        _listenerAdded = true;
      }
    } on PlatformException catch (e, st) {
      talker.handle(e, st, 'revenuecat_identify ${PurchasesErrorHelper.getErrorCode(e).name}');
    } catch (e, st) {
      talker.handle(e, st, 'revenuecat_identify');
    }
  }

  /// Session ended: RevenueCat back to an anonymous user. RevenueCat throws
  /// when the current user is already anonymous — ignored (R4.2).
  Future<void> logOut() async {
    _packages.clear();
    _currentUserId = null;
    if (!_configured) return;
    try {
      if (!await Purchases.isAnonymous) await Purchases.logOut();
    } catch (_) {}
  }

  void _requireConfigured() {
    if (!_configured) {
      throw ServerException(type: .serviceUnavailable, messageKey: ApiErrorKey.storeUnavailable);
    }
  }

  // ── Offerings ───────────────────────────────────────────────────────────

  Future<PaywallOfferingModel> getOffering() async {
    _requireConfigured();
    try {
      final offerings = await Purchases.getOfferings();
      final current = offerings.current;
      if (current == null) {
        throw ServerException(type: .notFound, messageKey: ApiErrorKey.offeringsLoadFailed);
      }

      _packages.clear();
      final packages = <PaywallPackageModel>[];
      for (final p in current.availablePackages) {
        final model = _toModel(p);
        if (model == null) continue;
        _packages[p.identifier] = p;
        packages.add(model);
      }
      if (packages.isEmpty) {
        throw ServerException(type: .notFound, messageKey: ApiErrorKey.offeringsLoadFailed);
      }

      final eligible = await _introEligibility(packages);
      final highlight = current.metadata['highlight'];
      final showFamily = current.metadata['show_family'];

      return PaywallOfferingModel(
        id: current.identifier,
        packages: [
          for (final p in packages) p.copyWith(trialEligible: eligible[p.productId] ?? true),
        ],
        highlightPackageId: highlight is String ? highlight : null,
        showFamily: showFamily is bool ? showFamily : true,
        copy: _copyOf(current.metadata['copy']),
      );
    } on ServerException {
      rethrow;
    } on PlatformException catch (e, st) {
      talker.handle(e, st, 'revenuecat_offerings ${PurchasesErrorHelper.getErrorCode(e).name}');
      throw _mapError(e, fallback: ApiErrorKey.offeringsLoadFailed);
    } catch (e, st) {
      talker.handle(e, st, 'revenuecat_offerings');
      throw ServerException(type: .unknown, messageKey: ApiErrorKey.offeringsLoadFailed);
    }
  }

  /// iOS: StoreKit eligibility ("unknown" → hide the trial, as RevenueCat
  /// recommends). Android: Play only returns offers the user is eligible for.
  Future<Map<String, bool>> _introEligibility(List<PaywallPackageModel> packages) async {
    if (!Platform.isIOS) return const {};
    final ids = [
      for (final p in packages)
        if (p.hasFreeTrial || p.introPriceString != null) p.productId,
    ];
    if (ids.isEmpty) return const {};
    try {
      final res = await Purchases.checkTrialOrIntroductoryPriceEligibility(ids);
      return {
        for (final id in ids)
          id: res[id]?.status == IntroEligibilityStatus.introEligibilityStatusEligible,
      };
    } catch (e, st) {
      talker.handle(e, st, 'revenuecat_eligibility');
      return {for (final id in ids) id: false};
    }
  }

  /// Bad copy metadata must never break the paywall: ARB strings are used.
  PaywallCopyModel _copyOf(Object? raw) {
    try {
      return PaywallCopyModel.fromMetadata(raw);
    } catch (e, st) {
      talker.handle(e, st, 'revenuecat_paywall_copy');
      return PaywallCopyModel.empty;
    }
  }

  PaywallPackageKind? _kindOf(Package p) {
    final productId = p.storeProduct.identifier;
    if (p.identifier == 'family_annual' || productId.startsWith('nour_family')) {
      return PaywallPackageKind.familyAnnual;
    }
    return switch (p.packageType) {
      PackageType.annual => PaywallPackageKind.annual,
      PackageType.monthly => PaywallPackageKind.monthly,
      _ => null,
    };
  }

  static BillingPeriod _periodFromIso(String? iso) {
    if (iso == null) return BillingPeriod.unknown;
    if (iso.endsWith('Y')) return BillingPeriod.year;
    if (iso.endsWith('M')) return BillingPeriod.month;
    if (iso.endsWith('W')) return BillingPeriod.week;
    return BillingPeriod.unknown;
  }

  static BillingPeriod _periodFromUnit(PeriodUnit unit) => switch (unit) {
        PeriodUnit.year => BillingPeriod.year,
        PeriodUnit.month => BillingPeriod.month,
        PeriodUnit.week => BillingPeriod.week,
        _ => BillingPeriod.unknown,
      };

  static int? _days(PeriodUnit unit, int n) => switch (unit) {
        PeriodUnit.day => n,
        PeriodUnit.week => n * 7,
        PeriodUnit.month => n * 30,
        _ => null,
      };

  PaywallPackageModel? _toModel(Package p) {
    final kind = _kindOf(p);
    if (kind == null) return null;
    final product = p.storeProduct;

    var hasTrial = false;
    int? trialDays;
    String? introPrice;
    BillingPeriod? introPeriod;

    final intro = product.introductoryPrice; // iOS (and Android legacy)
    final option = product.defaultOption; // Android (Play base plan + offer)
    if (option != null) {
      final free = option.freePhase;
      if (free != null) {
        hasTrial = true;
        final bp = free.billingPeriod;
        if (bp != null) trialDays = _days(bp.unit, bp.value);
      }
      final paid = option.introPhase;
      if (paid != null && paid.price.amountMicros > 0) {
        introPrice = paid.price.formatted;
        final bp = paid.billingPeriod;
        if (bp != null) introPeriod = _periodFromUnit(bp.unit);
      }
    } else if (intro != null) {
      if (intro.price == 0) {
        hasTrial = true;
        trialDays = _days(intro.periodUnit, intro.periodNumberOfUnits);
      } else {
        introPrice = intro.priceString;
        introPeriod = _periodFromUnit(intro.periodUnit);
      }
    }

    return PaywallPackageModel(
      id: p.identifier,
      kind: kind,
      productId: product.identifier,
      priceString: product.priceString,
      price: product.price,
      currencyCode: product.currencyCode,
      period: _periodFromIso(product.subscriptionPeriod),
      pricePerMonthString: product.pricePerMonthString,
      hasFreeTrial: hasTrial,
      trialDays: trialDays,
      introPriceString: introPrice,
      introPeriod: introPeriod,
    );
  }

  // ── Purchase / restore ──────────────────────────────────────────────────

  /// [upgradeFromProductId]: Android Solo → Family replacement (03 §7.6).
  Future<StorePurchaseOutcome> purchase(
    PaywallPackageModel package, {
    String? upgradeFromProductId,
  }) async {
    _requireConfigured();
    final p = _packages[package.id];
    if (p == null) {
      throw ServerException(type: .notFound, messageKey: ApiErrorKey.offeringsLoadFailed);
    }
    try {
      final change = (Platform.isAndroid && upgradeFromProductId != null)
          ? StoreProductChangeInfo(
              upgradeFromProductId,
              replacementMode: StoreReplacementMode.withTimeProration,
            )
          : null;
      await Purchases.purchase(PurchaseParams.package(p, productChangeInfo: change));
      return StorePurchaseOutcome.purchased;
    } on PlatformException catch (e, st) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) return StorePurchaseOutcome.cancelled;
      talker.handle(e, st, 'revenuecat_purchase ${code.name}');
      throw _mapError(e, fallback: ApiErrorKey.purchaseFailed);
    }
  }

  /// Returns whether the STORE reports an active entitlement — only used to
  /// pick the message; the server sync decides access.
  Future<bool> restore() async {
    _requireConfigured();
    try {
      final info = await Purchases.restorePurchases();
      return info.entitlements.active.isNotEmpty;
    } on PlatformException catch (e, st) {
      talker.handle(e, st, 'revenuecat_restore ${PurchasesErrorHelper.getErrorCode(e).name}');
      throw _mapError(e, fallback: ApiErrorKey.purchaseFailed);
    }
  }

  /// Active Solo product (Android upgrade old product). Store data is fine
  /// here: it only selects which product to replace.
  Future<String?> activeSoloProductId() async {
    if (!_configured) return null;
    try {
      final info = await Purchases.getCustomerInfo();
      for (final id in info.activeSubscriptions) {
        if (id.startsWith('nour_premium')) return id;
      }
    } catch (_) {}
    return null;
  }

  Future<String?> managementUrl() async {
    if (!_configured) return null;
    try {
      return (await Purchases.getCustomerInfo()).managementURL;
    } catch (_) {
      return null;
    }
  }

  /// PurchasesErrorCode → ApiErrorKey (03 §7.2 table).
  static ServerException mapErrorCode(PurchasesErrorCode code, {ApiErrorKey fallback = ApiErrorKey.purchaseFailed}) {
    final key = switch (code) {
      PurchasesErrorCode.paymentPendingError => ApiErrorKey.purchasePending,
      PurchasesErrorCode.productAlreadyPurchasedError => ApiErrorKey.alreadySubscribed,
      PurchasesErrorCode.receiptAlreadyInUseError ||
      PurchasesErrorCode.receiptInUseByOtherSubscriberError =>
        ApiErrorKey.purchaseOwnedByOtherAccount,
      PurchasesErrorCode.storeProblemError ||
      PurchasesErrorCode.networkError ||
      PurchasesErrorCode.offlineConnectionError =>
        ApiErrorKey.storeUnavailable,
      PurchasesErrorCode.purchaseNotAllowedError ||
      PurchasesErrorCode.insufficientPermissionsError =>
        ApiErrorKey.purchasesNotAllowed,
      _ => fallback,
    };
    return ServerException(type: .badRequest, messageKey: key, code: code.index);
  }

  static ServerException _mapError(PlatformException e, {required ApiErrorKey fallback}) =>
      mapErrorCode(PurchasesErrorHelper.getErrorCode(e), fallback: fallback);
}

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import 'datasources/premium_local_datasource.dart';
import 'datasources/premium_remote_datasource.dart';
import 'datasources/revenuecat_datasource.dart';
import 'models/paywall_package_model.dart';
import 'models/premium_status_model.dart';

final premiumRepoProvider = Provider(
  (ref) => PremiumRepo(
    remote: ref.read(premiumRemoteDataProvider),
    store: ref.read(revenueCatDataProvider),
    local: ref.read(premiumLocalDataProvider),
  ),
);

/// Premium repository. Store calls never unlock anything by themselves:
/// presenters follow every successful purchase/restore with [sync].
class PremiumRepo {
  PremiumRepo({required this.remote, required this.store, required this.local});

  final PremiumRemoteDatasource remote;
  final RevenueCatDatasource store;
  final PremiumLocalDatasource local;

  // Server (truth)
  Future<SuccessOrError<PremiumStatusModel>> getMyStatus() => Failure.exceptionsCatcher(remote.getMyStatus);
  Future<SuccessOrError<PremiumStatusModel>> sync() => Failure.exceptionsCatcher(remote.sync);
  Stream<DateTime?> watchEntitlement() => remote.watchEntitlement();
  Future<SuccessOrError<void>> markOnboardingPaywallShown() =>
      Failure.exceptionsCatcher(remote.markOnboardingPaywallShown);

  // Store (RevenueCat)
  Future<void> identifyStoreUser(String userId) => store.identify(userId);
  Future<void> logOutStoreUser() => store.logOut();
  Stream<void> get storeChanges => store.customerInfoChanges;
  bool get isStoreConfigured => store.isConfigured;
  Future<SuccessOrError<PaywallOfferingModel>> getOffering() => Failure.exceptionsCatcher(store.getOffering);
  Future<SuccessOrError<StorePurchaseOutcome>> purchase(PaywallPackageModel package, {String? upgradeFromProductId}) =>
      Failure.exceptionsCatcher(() => store.purchase(package, upgradeFromProductId: upgradeFromProductId));
  Future<SuccessOrError<bool>> restore() => Failure.exceptionsCatcher(store.restore);
  Future<String?> activeSoloProductId() => store.activeSoloProductId();
  Future<String?> storeManagementUrl() => store.managementUrl();

  // Local (display only)
  Future<CachedPremiumStatus?> readCache() => local.readCache();
  Future<void> writeCache(PremiumStatusModel status, {required String userId}) =>
      local.writeCache(status, userId: userId);
  Future<void> clearLocal() async {
    await local.clearCache();
    await local.clearNotices();
    await local.writeReciterWish(null);
  }
  Future<String?> readReciterWish() => local.readReciterWish();
  Future<void> writeReciterWish(String? name) => local.writeReciterWish(name);
  Future<DateTime?> bannerDismissedAt() => local.bannerDismissedAt();
  Future<void> dismissBanner() => local.setBannerDismissedAt(DateTime.now());
  Future<bool> wasNoticeShown(String key) => local.wasNoticeShown(key);
  Future<void> markNoticeShown(String key) => local.markNoticeShown(key);
}

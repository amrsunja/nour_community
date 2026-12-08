import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'constants/analytics_events.dart';
import 'constants/analytics_params.dart';
import 'datasources/analytics_remote_datasource.dart';

final analyticsRepoProvider = Provider(
  (ref) => AnalyticsRepo(
    remoteDatasource: ref.read(analyticsRemoteDataProvider),
  ),
);

/// Semantic analytics API for the whole app.
///
/// Presenters and widgets depend on this (`ref.read(analyticsRepoProvider)`)
/// and call intent-named methods — they never touch event-name strings or the
/// Firebase SDK directly. All methods are fire-and-forget (`unawaited`-safe).
class AnalyticsRepo {
  AnalyticsRepo({required this.remoteDatasource});

  final AnalyticsRemoteDatasource remoteDatasource;

  // ── Lifecycle / identity ────────────────────────────────────────────────
  Future<void> setEnabled(bool enabled) =>
      remoteDatasource.setCollectionEnabled(enabled);

  Future<void> identifyUser({required String? userId, bool? isAnonymous}) async {
    await remoteDatasource.setUserId(userId);
    if (isAnonymous != null) {
      await remoteDatasource.setUserProperty(
        name: 'account_type',
        value: isAnonymous ? 'anonymous' : 'connected',
      );
    }
  }

  // ── Screens / navigation ────────────────────────────────────────────────
  Future<void> trackScreen(String screenName) =>
      remoteDatasource.logScreenView(screenName: screenName);

  Future<void> trackFeatureOpen(String feature, {String? source}) =>
      remoteDatasource.logEvent(AnalyticsEvents.featureOpen, {
        AnalyticsParams.feature: feature,
        AnalyticsParams.source: source,
      });

  Future<void> trackButtonClick(String buttonId, {String? screen}) =>
      remoteDatasource.logEvent(AnalyticsEvents.buttonClick, {
        AnalyticsParams.buttonId: buttonId,
        AnalyticsParams.screen: screen,
      });

  // ── Onboarding ──────────────────────────────────────────────────────────
  Future<void> trackOnboardingPage(int pageIndex) =>
      remoteDatasource.logEvent(AnalyticsEvents.onboardingPageView, {
        AnalyticsParams.pageIndex: pageIndex,
      });

  Future<void> trackOnboardingComplete() =>
      remoteDatasource.logEvent(AnalyticsEvents.onboardingComplete);

  // ── Auth ────────────────────────────────────────────────────────────────
  Future<void> trackSignInClick({String method = 'unknown'}) =>
      remoteDatasource.logEvent(AnalyticsEvents.signInClick, {
        AnalyticsParams.method: method,
      });

  Future<void> trackLogin({String? method}) =>
      remoteDatasource.logLogin(method: method);

  Future<void> trackLogout({String method = 'manual'}) =>
      remoteDatasource.logEvent(AnalyticsEvents.logout, {
        AnalyticsParams.method: method,
      });

  // ── Daily quick actions ─────────────────────────────────────────────────
  Future<void> trackDailyVerseView({String source = 'dashboard'}) =>
      remoteDatasource.logEvent(AnalyticsEvents.dailyVerseView, {
        AnalyticsParams.source: source,
      });

  Future<void> trackDailyVerseListen({int? surah, int? ayah}) =>
      remoteDatasource.logEvent(AnalyticsEvents.dailyVerseListen, {
        AnalyticsParams.surah: surah,
        AnalyticsParams.ayah: ayah,
      });

  /// [period] = `morning` | `evening` | `daily`.
  Future<void> trackDailyDuaRecite({required String period}) =>
      remoteDatasource.logEvent(AnalyticsEvents.dailyDuaRecite, {
        AnalyticsParams.period: period,
      });

  Future<void> trackQuizStart() =>
      remoteDatasource.logEvent(AnalyticsEvents.quizStart);

  Future<void> trackQuizComplete({required int score, required int total}) =>
      remoteDatasource.logEvent(AnalyticsEvents.quizComplete, {
        AnalyticsParams.score: score,
        AnalyticsParams.total: total,
        AnalyticsParams.correctRatio:
            total > 0 ? (score / total).toStringAsFixed(2) : '0',
      });

  // ── Dhikr / Tasbih ──────────────────────────────────────────────────────
  Future<void> trackDhikrIncrement({
    required int dhikrId,
    String? phrase,
    int? count,
  }) async {
    return ;
    /*
    return remoteDatasource.logEvent(AnalyticsEvents.dhikrIncrement, {
        AnalyticsParams.dhikrId: dhikrId,
        AnalyticsParams.dhikrPhrase: phrase,
        AnalyticsParams.count: count,
      });
    */
  }

  Future<void> trackDhikrCycleComplete({
    required int dhikrId,
    String? phrase,
    required int cycles,
  }) =>
      remoteDatasource.logEvent(AnalyticsEvents.dhikrCycleComplete, {
        AnalyticsParams.dhikrId: dhikrId,
        AnalyticsParams.dhikrPhrase: phrase,
        AnalyticsParams.cycles: cycles,
      });

  Future<void> trackDhikrPhraseSelected({
    required int dhikrId,
    String? phrase,
  }) =>
      remoteDatasource.logEvent(AnalyticsEvents.dhikrPhraseSelected, {
        AnalyticsParams.dhikrId: dhikrId,
        AnalyticsParams.dhikrPhrase: phrase,
      });

  // ── Notifications (Adhan / Adhkar custom events) ────────────────────────
  /// [prayer] = `fajr|dhuhr|asr|maghrib|isha|all`.
  Future<void> trackAdhanToggle({
    required String prayer,
    required bool enabled,
  }) =>
      remoteDatasource.logEvent(AnalyticsEvents.adhanNotificationToggle, {
        AnalyticsParams.prayer: prayer,
        AnalyticsParams.enabled: enabled,
      });

  /// [period] = `morning` | `evening`.
  Future<void> trackAdhkarReminderToggle({
    required String period,
    required bool enabled,
  }) =>
      remoteDatasource.logEvent(AnalyticsEvents.adhkarNotificationToggle, {
        AnalyticsParams.period: period,
        AnalyticsParams.enabled: enabled,
      });

  Future<void> trackDailyAyahReminderToggle({required bool enabled}) =>
      remoteDatasource.logEvent(AnalyticsEvents.dailyAyahNotificationToggle, {
        AnalyticsParams.enabled: enabled,
      });

  // ── Premium (04 §11). Revenue comes from RevenueCat, never Firebase. ─────
  Future<void> trackPremium(String event, [Map<String, Object?> params = const {}]) =>
      remoteDatasource.logEvent(event, params);

  Future<void> trackPaywallViewed({required String context, String? offeringId}) =>
      trackPremium(AnalyticsEvents.paywallViewed, {'context': context, 'offering_id': offeringId});

  Future<void> trackPaywallPackageSelected({required String context, required String package}) =>
      trackPremium(AnalyticsEvents.paywallPackageSelected, {'context': context, 'package': package});

  Future<void> trackPaywallPurchase(
    String event, {
    required String context,
    required String package,
    bool? isTrial,
    String? errorCode,
  }) =>
      trackPremium(event, {
        'context': context,
        'package': package,
        'is_trial': isTrial,
        'error_code': errorCode,
      });

  Future<void> trackPaywallClosed({required String context, required int secondsVisible}) =>
      trackPremium(AnalyticsEvents.paywallClosed, {'context': context, 'seconds_visible': secondsVisible});

  /// [result] = `restored` | `none` | `other_account` | `error`.
  Future<void> trackPaywallRestoreResult(String result) =>
      trackPremium(AnalyticsEvents.paywallRestoreResult, {'result': result});

  Future<void> trackPremiumGateBlocked(String feature) =>
      trackPremium(AnalyticsEvents.premiumGateBlocked, {'feature': feature});

  Future<void> trackPremiumWelcomeViewed({required String plan, required bool isTrial}) =>
      trackPremium(AnalyticsEvents.premiumWelcomeViewed, {'plan': plan, 'is_trial': isTrial});

  // ── Family (05 §11). Never codes, names or other members' ids. ──────────
  Future<void> trackFamily(String event, [Map<String, Object?> params = const {}]) =>
      remoteDatasource.logEvent(event, params);

  /// Dua Wall events (AnalyticsEvents.duaWall*). No text, names or ids.
  Future<void> trackDuaWall(String event, [Map<String, Object?> params = const {}]) =>
      remoteDatasource.logEvent(event, params);

  // ── Quiz History ────────────────────────────────────────────────────────
  Future<void> trackQuizHistory(String event, [Map<String, Object?> params = const {}]) =>
      remoteDatasource.logEvent(event, params);

  // ── Settings ────────────────────────────────────────────────────────────
  Future<void> trackSettingsOpen() =>
      remoteDatasource.logEvent(AnalyticsEvents.settingsOpen);

  Future<void> trackSettingChanged({
    required String key,
    required String value,
  }) =>
      remoteDatasource.logEvent(AnalyticsEvents.settingChanged, {
        AnalyticsParams.settingKey: key,
        AnalyticsParams.settingValue: value,
      });

  // ── Deep links ──────────────────────────────────────────────────────────
  /// [target] = `DeepLinkTarget.analyticsName` (e.g. `family_join`, `ayah`),
  /// [source] = `DeepLinkSource.value` (`os`, `push`, `local_notification`…).
  Future<void> trackDeepLinkOpened({
    required String target,
    required String source,
  }) =>
      remoteDatasource.logEvent(AnalyticsEvents.deeplinkOpened, {
        'target': target,
        AnalyticsParams.source: source,
      });
}

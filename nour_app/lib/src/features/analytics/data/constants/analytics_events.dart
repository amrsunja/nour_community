/// Centralised catalogue of Firebase Analytics **event names**.
///
/// Rules (Firebase): snake_case, <= 40 chars, start with a letter, only
/// `[a-z0-9_]`. Keep names stable — renaming an event splits its history in
/// the console. Reserved names (`screen_view`, `login`, etc.) are emitted
/// through the dedicated SDK helpers, not [AnalyticsEvents].
abstract class AnalyticsEvents {
  AnalyticsEvents._();

  // ── Navigation / generic ────────────────────────────────────────────────
  /// A primary feature surface was opened (tool, library, calculator…).
  static const featureOpen = 'feature_open';

  /// A tracked button/CTA was tapped (carries `button_id` + `screen`).
  static const buttonClick = 'button_click';

  // ── Onboarding ──────────────────────────────────────────────────────────
  static const onboardingPageView = 'onboarding_page_view';
  static const onboardingComplete = 'onboarding_complete';

  // ── Auth ────────────────────────────────────────────────────────────────
  /// Tap on a "sign in / connect" CTA (intent, before the SDK `login`).
  static const signInClick = 'sign_in_click';
  static const logout = 'logout';

  // ── Daily quick actions ─────────────────────────────────────────────────
  static const dailyVerseView = 'daily_verse_view';
  static const dailyVerseListen = 'daily_verse_listen';
  static const dailyDuaRecite = 'daily_dua_recite';
  static const quizStart = 'quiz_start';
  static const quizComplete = 'quiz_complete';

  // ── Dhikr / Tasbih ──────────────────────────────────────────────────────
  static const dhikrIncrement = 'dhikr_increment';
  static const dhikrCycleComplete = 'dhikr_cycle_complete';
  static const dhikrPhraseSelected = 'dhikr_phrase_selected';

  // ── Notifications (custom: Adhan) ───────────────────────────────────────
  static const adhanNotificationToggle = 'adhan_notification_toggle';
  static const adhkarNotificationToggle = 'adhkar_notification_toggle';
  static const dailyAyahNotificationToggle = 'daily_ayah_notif_toggle';

  // ── Premium (docs/v2_premium/04 §11) — no prices / revenue here ─────────
  static const paywallViewed = 'paywall_viewed';
  static const paywallPackageSelected = 'paywall_package_selected';
  static const paywallPurchaseStarted = 'paywall_purchase_started';
  static const paywallPurchaseSucceeded = 'paywall_purchase_succeeded';
  static const paywallPurchaseCancelled = 'paywall_purchase_cancelled';
  static const paywallPurchaseFailed = 'paywall_purchase_failed';
  static const paywallClosed = 'paywall_closed';
  static const paywallRestoreTapped = 'paywall_restore_tapped';
  static const paywallRestoreResult = 'paywall_restore_result';
  static const premiumBannerViewed = 'premium_banner_viewed';
  static const premiumBannerTapped = 'premium_banner_tapped';
  static const premiumBannerDismissed = 'premium_banner_dismissed';
  static const premiumGateBlocked = 'premium_gate_blocked';
  static const premiumWelcomeViewed = 'premium_welcome_viewed';

  // ── Family (docs/v2_premium/05 §11) — never codes, names or user ids ────
  static const familyHubViewed = 'family_hub_viewed';
  static const familyInviteCreated = 'family_invite_created';
  static const familyInviteShared = 'family_invite_shared';
  static const familyInviteQrShown = 'family_invite_qr_shown';
  static const familyInviteCodeCopied = 'family_invite_code_copied';
  static const familyJoinStarted = 'family_join_started';
  static const familyJoinPreviewResult = 'family_join_preview_result';
  static const familyJoinResult = 'family_join_result';
  static const familyLeft = 'family_left';
  static const familyMemberRemoved = 'family_member_removed';
  static const familyDissolved = 'family_dissolved';
  static const familyLeaderboardPeriodChanged = 'family_leaderboard_period_changed';
  static const familyGoalCreated = 'family_goal_created';
  static const familyGoalCompleted = 'family_goal_completed';

  // ── Dua Wall — never the dua text, names or user ids ───────────────────
  static const duaWallPosted = 'dua_wall_posted';
  static const duaWallEdited = 'dua_wall_edited';
  static const duaWallDeleted = 'dua_wall_deleted';
  static const duaWallAmeen = 'dua_wall_ameen';
  static const duaWallReported = 'dua_wall_reported';

  // Quiz History (Devis AD202610-13)
  static const quizHistoryOpened = 'quiz_history_opened';
  static const quizHistoryUniverseOpened = 'quiz_history_universe_opened';
  static const quizHistoryLevelStarted = 'quiz_history_level_started';
  static const quizHistoryLevelFinished = 'quiz_history_level_finished';
  static const quizHistoryNoEnergy = 'quiz_history_no_energy';
  static const quizHistoryPremiumTapped = 'quiz_history_premium_tapped';
  static const duaWallDailyLimitHit = 'dua_wall_daily_limit_hit';

  // ── Settings ────────────────────────────────────────────────────────────
  static const settingsOpen = 'settings_open';
  static const settingChanged = 'setting_changed';

  // ── Deep links (docs/v2_premium/06 §2.3) ────────────────────────────────
  /// A link was opened (`target`, `source`). Never carries ids or codes.
  static const deeplinkOpened = 'deeplink_opened';
}

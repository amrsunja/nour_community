/// Where a paywall was opened from. Changes the paywall header (illustration,
/// title, subtitle, first benefit) and the analytics — never the purchase
/// logic (docs/v2_premium/04 §1).
enum PaywallContext {
  onboarding('onboarding'),
  homeBanner('home_banner'),
  settings('settings'),
  duaWall('dua_wall'),
  reciter('reciter'),
  widget('widget'),
  family('family'),
  quizHistory('quiz_history'),
  deepLink('deep_link');

  const PaywallContext(this.value);

  /// Stable value used in routes (`?ctx=`), deep links and analytics.
  final String value;

  static PaywallContext fromValue(String? value) => PaywallContext.values.firstWhere(
        (c) => c.value == value || c.name == value,
        orElse: () => PaywallContext.deepLink,
      );

  /// Contextual paywalls first show a short teaser sheet (Figma "Share your
  /// dua with the community" / "Unlock your favorite reciters").
  bool get hasTeaser => this == duaWall || this == reciter;
}

/// Hard = enforced by the backend (RLS / RPC check with fn_is_premium); the
/// client gate is UX only. Soft = client-only, for content we cannot protect
/// server-side (public audio CDN, local widgets). See 04 §5.3.
enum GateType { hard, soft }

/// THE registry of Premium features. Every Premium check in the app goes
/// through `PremiumFeature.` (grep-ability is a requirement, 04 §5.1).
enum PremiumFeature {
  /// Posting on the Dua Wall (second quote) — RLS uses fn_current_user_is_premium().
  duaWallPost(paywall: PaywallContext.duaWall, gate: GateType.hard),

  /// Reciters outside `app_config.free_reciters` — audio is on a public CDN.
  premiumReciter(paywall: PaywallContext.reciter, gate: GateType.soft),

  /// Medium / large home-screen widgets (next phase). The small prayer widget
  /// is free. Native code applies the date rule of `widgetPremiumAccess`.
  premiumWidgets(paywall: PaywallContext.widget, gate: GateType.soft),

  /// Family hub actions — every family RPC checks membership server-side.
  familyHub(paywall: PaywallContext.family, gate: GateType.hard),

  /// Quiz History levels after `app_config.quiz_history_free_levels`:
  /// fn_qh_start_level re-checks fn_is_premium.
  quizHistory(paywall: PaywallContext.quizHistory, gate: GateType.hard);

  const PremiumFeature({required this.paywall, required this.gate});

  final PaywallContext paywall;
  final GateType gate;

  String get analyticsName => switch (this) {
        PremiumFeature.duaWallPost => 'dua_wall_post',
        PremiumFeature.premiumReciter => 'premium_reciter',
        PremiumFeature.premiumWidgets => 'premium_widgets',
        PremiumFeature.familyHub => 'family_hub',
        PremiumFeature.quizHistory => 'quiz_history',
      };
}

/// What a paywall returns to whoever opened it.
enum PaywallResult { purchased, restored, closed }

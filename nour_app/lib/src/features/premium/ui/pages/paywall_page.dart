import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/app_store_name.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/features/mosques/ui/state_management/my_mosques_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/core/utils/url_launcher_service.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models/paywall_copy_model.dart';
import '../../data/models/paywall_package_model.dart';
import '../../domain/premium_features.dart';
import '../state_management/paywall_provider.dart';
import '../state_management/premium_provider.dart';
import '../state_management/reciter_wish_provider.dart';
import '../widgets/paywall_offer_card.dart';
import '../widgets/premium_widgets.dart';

/// Horizontal inset of the paywall content (Figma: 35–40 px, wider than the
/// app-wide [kPageHorzPadding]).
const double kPaywallHorzPadding = 40;

/// THE paywall (docs/v2_premium/04 §1–§3, Figma "Paywall & upsell").
/// One page for every context; the context only changes the header and the
/// analytics, never the purchase logic.
@RoutePage()
class PaywallPage extends HookConsumerWidget {
  const PaywallPage({
    super.key,
    @QueryParam('ctx') this.ctx,
    @QueryParam('fromGate') this.fromGate = false,
  });

  /// [PaywallContext.value].
  final String? ctx;

  /// Opened by PremiumGate: pop with the result instead of replacing the
  /// page with the welcome screen.
  final bool fromGate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final context0 = PaywallContext.fromValue(ctx);
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final nav = ref.read(navigationServicesProvider);
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    final provider = paywallProvider(context0);
    final presenter = ref.read(provider.notifier);
    final paywall = ref.watch(provider);
    final premium = ref.watch(premiumProvider);
    final canSell = ref.watch(canSellPremiumProvider);

    void close([PaywallResult result = PaywallResult.closed]) {
      presenter.trackClosed();
      if (context.router.canPop()) {
        context.router.maybePop(result);
      } else {
        nav.toHome();
      }
      // End of onboarding: closing goes straight Home. No sign-in prompt
      // right after a "no" (04 §4.1); the profile keeps "Connect my account".
    }

    // Init + one-shot events.
    useEffect(() {
      presenter.init();
      final sub = presenter.singleEvents.listen((event) async {
        switch (event) {
          case PaywallConfirmedEvent(:final plan, :final restored):
            if (!context.mounted) return;
            if (fromGate) {
              context.router.maybePop(restored ? PaywallResult.restored : PaywallResult.purchased);
            } else {
              nav.toPremiumWelcome(plan: plan, replace: true);
            }
          case PaywallLeaveFamilyFirstEvent(:final ownerName):
            if (!context.mounted) return;
            final ok = await _confirmLeaveFamily(context, ref, ownerName);
            if (ok) {
              final pkg = _selectedPackage(ref, presenter);
              if (pkg != null) await presenter.purchase(pkg, leaveFamilyConfirmed: true);
            }
        }
      });
      return sub.cancel;
    }, const []);

    // Stale navigation (04 §3), checked once at open: already Premium and not
    // here to get a Family Pack → leave. Later changes are handled by the
    // presenter's confirmation event (no double navigation).
    useEffect(() {
      final status = ref.read(premiumProvider).status;
      final wantsFamily = context0 == PaywallContext.family && !status.isFamilyOwner;
      if (ref.read(isPremiumProvider) && !wantsFamily) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          fromGate ? context.router.maybePop(PaywallResult.restored) : close();
        });
      }
      return null;
    }, const []);

    if (!canSell) {
      return _ComingSoon(onClose: () => close());
    }

    final offering = premium.offering;
    final visible = offering == null ? const <PaywallPackageModel>[] : presenter.visiblePackages(offering, premium.status);
    final selected = offering == null ? null : presenter.selected(visible, offering);
    final busy = paywall.isBusy;
    final activating = paywall.phase == PaywallPhase.activating || paywall.phase == PaywallPhase.activationDelayed;

    // Wording: RevenueCat offering metadata first, ARB as the fallback.
    final copy = offering?.copy ?? PaywallCopyModel.empty;
    final lang = l10n.localeName;
    final isOnboarding = context0 == PaywallContext.onboarding;
    // Onboarding may get its own remote copy; otherwise it keeps `default`.
    final screen = copy.screens[_screenKey(context0)] ?? (isOnboarding ? copy.screens['default'] : null);
    final wish = isOnboarding ? ref.watch(reciterWishProvider) : null;
    final (arbTitle, arbSubtitle) = wish != null
        ? (l10n.paywall_title_onboarding_reciter(wish.displayName), l10n.paywall_subtitle_onboarding)
        : _header(l10n, context0);
    // A pick made during onboarding always leads: remote copy can't know it.
    final title = wish != null ? arbTitle : screen?.title?.resolve(lang) ?? arbTitle;
    final subtitle = wish != null ? arbSubtitle : screen?.subtitle?.resolve(lang) ?? arbSubtitle;
    final trialDays = selected?.showsTrial ?? false ? selected?.trialDays?.toString() : null;
    final selectPlan = selected?.showsTrial ?? false
        ? copy.selectPlanTrial?.format(lang, {'days': trialDays}) ?? l10n.paywall_select_plan_trial
        : copy.selectPlan?.format(lang) ?? l10n.paywall_select_plan;

    // Intro: the lantern drops first, then every element arrives one after
    // another (step i starts after the lantern has landed).
    Widget animated(Widget w, int step) => reduceMotion
        ? w.animate().fadeIn(duration: 250.ms)
        : w
            .animate(delay: Duration(milliseconds: 700 + 140 * step))
            .fadeIn(duration: 500.ms, curve: Curves.easeOut)
            .moveY(begin: 24, end: 0, duration: 650.ms, curve: Curves.easeOutBack)
            .scaleXY(begin: 0.96, end: 1, duration: 650.ms, curve: Curves.easeOutCubic);

    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) presenter.trackClosed();
      },
      child: UIGradientLinedScaffold(
        body: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(kPaywallHorzPadding, 8, kPaywallHorzPadding, 16),
                    child: Column(
                      children: [
                        _Lantern(reduceMotion: reduceMotion),
                        const UISpace.vert(8),
                        animated(
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: typo.inter.display.copyWith(color: UIColorsToken.white, height: 1.15),
                          ),
                          1,
                        ),
                        const UISpace.vert(12),
                        animated(
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph),
                          ),
                          2,
                        ),
                        const UISpace.vert(24),
                        if (isOnboarding) ...[
                          animated(_OnboardingPlanCard(wish: wish), 3),
                          const UISpace.vert(20),
                        ],
                        // The card animates as one block; its rows must not
                        // run their own delays, or they'd start before the card.
                        animated(
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // Gold glow under the card's bottom edge.
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: -28,
                                height: 72,
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(colors: [
                                        UIColorsToken.yellow.withValues(alpha: 0.3),
                                        UIColorsToken.yellow.withValues(alpha: 0),
                                      ]),
                                    ),
                                  ),
                                ),
                              ),
                              PremiumBenefitsCard(
                                benefits: benefitsFor(context0),
                                rows: screen?.benefitsIn(lang),
                                animate: false,
                              ),
                            ],
                          ),
                          3,
                        ),
                        const UISpace.vert(28),
                        animated(
                          Text(
                            selectPlan,
                            style: typo.inter.title.copyWith(color: UIColorsToken.white),
                          ),
                          4,
                        ),
                        const UISpace.vert(16),
                        if (offering == null && premium.offeringFailed)
                          _OfferingsError(onRetry: presenter.retryOffering)
                        else if (offering == null)
                          const _OffersSkeleton()
                        else
                          for (var i = 0; i < visible.length; i++) ...[
                            animated(
                              PaywallOfferCard(
                                package: visible[i],
                                selected: visible[i] == selected,
                                enabled: !busy,
                                savingsPercent: offering.annualSavingsPercent,
                                comparePriceString: visible[i].kind == PaywallPackageKind.annual
                                    ? _monthlyTotal(context, offering.byKind(PaywallPackageKind.monthly), visible[i])
                                    : null,
                                copy: copy.packages[visible[i].id],
                                onTap: () => presenter.select(visible[i]),
                              ),
                              5 + i,
                            ),
                            const UISpace.vert(12),
                          ],
                        if (isOnboarding && selected != null && selected.showsTrial) ...[
                          const UISpace.vert(8),
                          _TrialTimeline(days: selected.trialDays ?? 7),
                          const UISpace.vert(12),
                        ],
                        if (selected != null) ...[
                          const UISpace.vert(4),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: _TrialLine(key: ValueKey(selected.id), package: selected, template: copy.trialLine),
                          ),
                        ],
                        const UISpace.vert(20),
                        // Submit sits inside the list, after the plans: nothing
                        // is overlaid on the offers or the footer.
                        animated(
                          _BottomBar(
                            package: selected,
                            copy: copy,
                            busy: paywall.phase == PaywallPhase.purchasing,
                            disabled: busy || selected == null,
                            onTap: selected == null ? null : () => presenter.purchase(selected),
                          ),
                          5 + visible.length,
                        ),
                        const UISpace.vert(20),
                        animated(
                          _Footer(
                            enabled: !busy,
                            onRestore: presenter.restore,
                            restoring: paywall.phase == PaywallPhase.restoring,
                          ),
                          6 + visible.length,
                        ),
                        const UISpace.vert(12),
                        if (selected != null) animated(_LegalText(package: selected), 7 + visible.length),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            // Close: visible immediately, ≥ 44×44 (Apple 3.1.2).
            PositionedDirectional(
              top: 4,
              end: 8,
              child: Semantics(
                button: true,
                label: l10n.paywall_close,
                child: UITap(
                  onTap: busy ? null : () => close(),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(
                      Icons.close_rounded,
                      color: busy ? UIColorsToken.textYellowDarker : UIColorsToken.textYellow,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
            if (activating)
              _ActivatingOverlay(
                delayed: paywall.phase == PaywallPhase.activationDelayed,
                onClose: () => close(),
              ),
          ],
        ),
      ),
    );
  }

  /// Twelve months at the monthly store price, formatted in the store's
  /// currency: the undiscounted yearly price the savings badge compares to.
  static String? _monthlyTotal(BuildContext context, PaywallPackageModel? monthly, PaywallPackageModel annual) {
    if (monthly == null || monthly.price <= 0) return null;
    final total = monthly.price * 12;
    try {
      return NumberFormat.currency(
        locale: Localizations.localeOf(context).toLanguageTag(),
        name: annual.currencyCode,
      ).format(total);
    } catch (_) {
      return NumberFormat.currency(name: annual.currencyCode).format(total);
    }
  }

  /// Metadata `copy.screens` key: contextual paywalls have their own header,
  /// every other context uses `default` (same split as [_header]).
  static String _screenKey(PaywallContext ctx) => switch (ctx) {
        PaywallContext.duaWall ||
        PaywallContext.reciter ||
        PaywallContext.family ||
        PaywallContext.widget ||
        PaywallContext.quizHistory ||
        PaywallContext.onboarding => ctx.value,
        _ => 'default',
      };

  static (String, String) _header(AppLocale l10n, PaywallContext ctx) => switch (ctx) {
        PaywallContext.duaWall => (l10n.paywall_title_dua_wall, l10n.paywall_subtitle_dua_wall),
        PaywallContext.reciter => (l10n.paywall_title_reciter, l10n.paywall_subtitle_reciter),
        PaywallContext.family => (l10n.paywall_title_family, l10n.paywall_subtitle_family),
        PaywallContext.widget => (l10n.paywall_title_widget, l10n.paywall_subtitle_widget),
        PaywallContext.quizHistory => (l10n.paywall_title_quiz_history, l10n.paywall_subtitle_quiz_history),
        PaywallContext.onboarding => (l10n.paywall_title_onboarding, l10n.paywall_subtitle_onboarding),
        _ => (l10n.paywall_title_default, l10n.paywall_subtitle_default),
      };

  static PaywallPackageModel? _selectedPackage(WidgetRef ref, PaywallPresenter presenter) {
    final premium = ref.read(premiumProvider);
    final offering = premium.offering;
    if (offering == null) return null;
    return presenter.selected(presenter.visiblePackages(offering, premium.status), offering);
  }

  static Future<bool> _confirmLeaveFamily(BuildContext context, WidgetRef ref, String? ownerName) async {
    final l10n = ref.read(l10nProvider);
    final res = await UIBottomSheet.show<bool>(
      context: context,
      builder: (ctx) {
        final typo = UITheme.of(ctx).typo;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.paywall_leave_family_title(ownerName ?? l10n.family_owner_fallback),
                  textAlign: TextAlign.center,
                  style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white),
                ),
                const UISpace.vert(10),
                Text(
                  l10n.paywall_leave_family_desc,
                  textAlign: TextAlign.center,
                  style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
                ),
                const UISpace.vert(24),
                UIButton.primary(
                  label: l10n.paywall_leave_family_cta,
                  fullWidth: true,
                  onTap: () => Navigator.of(ctx).pop(true),
                ),
                UIButton.textual(
                  label: l10n.common_cancel,
                  fullWidth: true,
                  onTap: () => Navigator.of(ctx).pop(false),
                ),
              ],
            ),
          ),
        );
      },
    );
    return res ?? false;
  }
}

class _Lantern extends StatelessWidget {
  const _Lantern({required this.reduceMotion});
  final bool reduceMotion;

  static const double _height = 300;

  @override
  Widget build(BuildContext context) {
    final image = Assets.images.premiumLantern.image(height: _height, filterQuality: FilterQuality.medium);
    if (reduceMotion) return image;
    // Gentle swing around the hanging point + soft glow.
    final lantern = Stack(
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: _height / 2 - 120,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  UIColorsToken.yellow.withValues(alpha: 0.25),
                  UIColorsToken.yellow.withValues(alpha: 0),
                ]),
              ),
            ).animate(onPlay: (c) => c.repeat(reverse: true)).scaleXY(begin: 0.85, end: 1.1, duration: 1800.ms),
          ),
        ),
        image
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .rotate(begin: -0.008, end: 0.008, alignment: Alignment.topCenter, duration: 2400.ms, curve: Curves.easeInOut),
      ],
    );
    // Elastic drop from above the top edge, then the gentle swing takes over.
    return lantern
        .animate()
        .fadeIn(duration: 300.ms)
        .moveY(begin: -_height - 40, end: 0, duration: 1400.ms, curve: Curves.elasticOut);
  }
}

/// End-of-onboarding recap: "your Nour is ready" with the user's own
/// answers, and the Premium reciter they picked (included in the trial).
class _OnboardingPlanCard extends HookConsumerWidget {
  const _OnboardingPlanCard({required this.wish});

  final ReciterType? wish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The mosque was saved server-side during onboarding; after an app restart
    // the in-memory provider is empty, so (re)load it. No-op if fresh.
    useEffect(() {
      unawaited(ref.read(myMosquesProvider.notifier).init());
      return null;
    }, const []);
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final minutes = ref.watch(profileProvider.select((s) => s.profile?.dailyPracticeTime ?? 0));
    final mosque = ref.watch(myMosquesProvider.select((s) => s.principal?.name));

    final rows = <(IconData, String, String, bool)>[
      if (wish != null) (Icons.graphic_eq_rounded, l10n.paywall_plan_voice, wish!.displayName, true),
      if (minutes > 0) (Icons.timer_outlined, l10n.paywall_plan_goal, l10n.paywall_plan_goal_value(minutes), false),
      if (mosque != null && mosque.isNotEmpty) (Icons.mosque_outlined, l10n.paywall_plan_mosque, mosque, false),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return UIGradientCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.paywall_plan_title,
            style: typo.inter.title.copyWith(color: UIColorsToken.white),
          ),
          for (final (icon, label, value, premium) in rows) ...[
            const UISpace.vert(12),
            Row(
              children: [
                Icon(icon, size: 20, color: UIColorsToken.textYellow),
                const UISpace.horz(10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textParagraph)),
                      Text(value, style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.white)),
                    ],
                  ),
                ),
                if (premium) PremiumBadge(label: l10n.paywall_plan_in_trial),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Today → reminder → first payment. Answers "when will I be charged?"
/// before the user has to ask (the reminder is scheduled by PremiumPresenter).
class _TrialTimeline extends ConsumerWidget {
  const _TrialTimeline({required this.days});

  final int days;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final reminderDay = (days - 2).clamp(1, days);
    final steps = <(IconData, String, String)>[
      (Icons.lock_open_rounded, l10n.paywall_timeline_today, l10n.paywall_timeline_today_desc),
      (Icons.notifications_active_outlined, l10n.paywall_timeline_day(reminderDay), l10n.paywall_timeline_reminder_desc),
      (Icons.workspace_premium_outlined, l10n.paywall_timeline_day(days), l10n.paywall_timeline_billing_desc),
    ];

    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 32,
                  child: Column(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: i == 0 ? UIColorsToken.bgSecondYellow : null,
                          border: i == 0 ? null : Border.all(color: UIColorsToken.textYellow.withValues(alpha: 0.5)),
                        ),
                        child: Icon(
                          steps[i].$1,
                          size: 16,
                          color: i == 0 ? UIColorsToken.black : UIColorsToken.textYellow,
                        ),
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(width: 2, color: UIColorsToken.textYellow.withValues(alpha: 0.3)),
                        ),
                    ],
                  ),
                ),
                const UISpace.horz(12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: 5, bottom: i < steps.length - 1 ? 16 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(steps[i].$2, style: typo.inter.title.copyWith(color: UIColorsToken.white)),
                        const UISpace.vert(2),
                        Text(steps[i].$3, style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TrialLine extends ConsumerWidget {
  const _TrialLine({super.key, required this.package, this.template});
  final PaywallPackageModel package;

  /// Metadata `trial_line` (`{days}`, `{price}`), ARB fallback.
  final LocalizedText? template;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final price = '${package.priceString}${periodSuffix(l10n, package.period)}';
    final String text;
    if (package.showsTrial) {
      text = template?.format(l10n.localeName, {'days': package.trialDays?.toString(), 'price': price}) ??
          l10n.paywall_trial_then(package.trialDays ?? 7, price);
    } else if (package.showsIntroPrice) {
      text = l10n.paywall_intro_then(package.introPriceString!, price);
    } else {
      text = l10n.paywall_billed(price);
    }
    return Text(
      text,
      textAlign: TextAlign.center,
      style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textYellow),
    );
  }
}

class _BottomBar extends ConsumerWidget {
  const _BottomBar({
    required this.package,
    required this.busy,
    required this.disabled,
    required this.onTap,
    this.copy = PaywallCopyModel.empty,
  });

  final PaywallPackageModel? package;
  final bool busy;
  final bool disabled;
  final VoidCallback? onTap;
  final PaywallCopyModel copy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final trial = package?.showsTrial ?? false;
    final label = trial
        ? copy.ctaTrial?.format(l10n.localeName, {'days': package?.trialDays?.toString()}) ??
            l10n.paywall_cta_start_trial(package?.trialDays ?? 7)
        : copy.cta?.format(l10n.localeName) ?? l10n.paywall_cta_continue;
    final button = UIButton.primary(
      label: label,
      fullWidth: true,
      isBusy: busy,
      onTap: disabled ? null : onTap,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        disabled || MediaQuery.of(context).disableAnimations ? button : UiRepeatShimerAnimation(child: button),
        const UISpace.vert(8),
        Text(
          l10n.paywall_cancel_anytime,
          style: typo.inter.caption.copyWith(color: UIColorsToken.textYellowDarker),
        ),
        if (trial) ...[
          const UISpace.vert(2),
          Text(
            l10n.paywall_trial_reminder,
            textAlign: TextAlign.center,
            style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textParagraph),
          ),
        ],
      ],
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer({required this.enabled, required this.onRestore, required this.restoring});

  final bool enabled;
  final bool restoring;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final style = typo.inter.caption.copyWith(color: UIColorsToken.textYellow);
    Widget link(String label, VoidCallback? onTap) => UITap(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Text(label, style: style),
          ),
        );
    final dot = Text('·', style: style.copyWith(color: UIColorsToken.textParagraph));
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        restoring
            ? const Padding(
                padding: EdgeInsets.all(10),
                child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: UIColorsToken.textYellow)),
              )
            : link(l10n.paywall_restore, enabled ? onRestore : null),
        dot,
        link(l10n.paywall_terms, () => UrlLauncherService.openExternal(kTermsOfUseUrl)),
        dot,
        link(l10n.paywall_privacy, () => UrlLauncherService.openExternal(kPrivacyPolicyUrl)),
      ],
    );
  }
}

/// Apple 3.1.2 / Google subscription policy fine print.
class _LegalText extends ConsumerWidget {
  const _LegalText({required this.package});
  final PaywallPackageModel package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final name = switch (package.kind) {
      PaywallPackageKind.annual => l10n.paywall_offer_annual,
      PaywallPackageKind.monthly => l10n.paywall_offer_monthly,
      PaywallPackageKind.familyAnnual => l10n.paywall_offer_family,
    };
    return Text(
      l10n.paywall_legal_autorenew(
        'Nour Premium · $name',
        '${package.priceString}${periodSuffix(l10n, package.period)}',
        appStoreName,
      ),
      textAlign: TextAlign.center,
      style: typo.inter.smallCaption.copyWith(color: UIColorsToken.white.withValues(alpha: 0.4)),
    );
  }
}

class _OffersSkeleton extends StatelessWidget {
  const _OffersSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: UIColorsToken.bgSurface,
      highlightColor: UIColorsToken.bgTertiaryGreen,
      child: Column(
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              height: i == 0 ? 74 : 56,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(12)),
            ),
        ],
      ),
    );
  }
}

class _OfferingsError extends ConsumerWidget {
  const _OfferingsError({required this.onRetry});
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Text(
            l10n.paywall_offers_error,
            textAlign: TextAlign.center,
            style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
          ),
          const UISpace.vert(12),
          UIButton.secondary(label: l10n.common_retry, isSmall: true, onTap: () => onRetry()),
        ],
      ),
    );
  }
}

class _ActivatingOverlay extends ConsumerWidget {
  const _ActivatingOverlay({required this.delayed, required this.onClose});
  final bool delayed;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return Positioned.fill(
      child: ColoredBox(
        color: UIColorsToken.bgPrimary.withValues(alpha: 0.92),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Assets.images.premiumStar
                    .image(height: 120)
                    .animate(onPlay: (c) => c.repeat(reverse: true))
                    .scaleXY(begin: 0.9, end: 1.05, duration: 900.ms)
                    .shimmer(duration: 1500.ms, color: UIColorsToken.white.withValues(alpha: 0.3)),
                const UISpace.vert(28),
                Text(
                  delayed ? l10n.paywall_activation_delayed : l10n.paywall_activating,
                  textAlign: TextAlign.center,
                  style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white),
                ),
                if (delayed) ...[
                  const UISpace.vert(24),
                  UIButton.secondary(label: l10n.common_close, onTap: onClose),
                ] else ...[
                  const UISpace.vert(20),
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2, color: UIColorsToken.textYellow),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ComingSoon extends ConsumerWidget {
  const _ComingSoon({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return UIGradientLinedScaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: UITap(
                onTap: onClose,
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(Icons.close_rounded, color: UIColorsToken.textYellow),
                ),
              ),
            ),
            const Spacer(),
            Assets.images.premiumStar.image(height: 140),
            const UISpace.vert(24),
            Text(
              l10n.premium_coming_soon,
              textAlign: TextAlign.center,
              style: typo.inter.largeTitle.copyWith(color: UIColorsToken.white),
            ),
            const UISpace.vert(8),
            Text(
              l10n.premium_coming_soon_desc,
              textAlign: TextAlign.center,
              style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph),
            ),
            const Spacer(flex: 2),
            UIButton.primary(label: l10n.premium_got_it, fullWidth: true, onTap: onClose),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/url_launcher_service.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models/paywall_package_model.dart';
import '../../domain/premium_features.dart';
import '../state_management/paywall_provider.dart';
import '../state_management/premium_provider.dart';
import '../widgets/paywall_offer_card.dart';
import '../widgets/premium_widgets.dart';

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
      // End of onboarding: closing keeps today's behaviour, i.e. the sign-in
      // prompt for anonymous users (04 §4.1).
      if (context0 == PaywallContext.onboarding &&
          result == PaywallResult.closed &&
          (supabaseClient.auth.currentUser?.isAnonymous ?? false)) {
        nav.pushSignIn();
      }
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

    final (title, subtitle) = _header(l10n, context0);

    Widget animated(Widget w, int i) => reduceMotion
        ? w.animate().fadeIn(duration: 250.ms)
        : w
            .animate(delay: Duration(milliseconds: 60 * i))
            .fadeIn(duration: 350.ms, curve: Curves.easeOutCubic)
            .moveY(begin: 16, end: 0, curve: Curves.easeOutCubic);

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
                    padding: const EdgeInsets.fromLTRB(kPageHorzPadding, 8, kPageHorzPadding, 16),
                    child: Column(
                      children: [
                        animated(_Lantern(reduceMotion: reduceMotion), 0),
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
                        animated(PremiumBenefitsCard(benefits: benefitsFor(context0), animate: !reduceMotion), 3),
                        const UISpace.vert(28),
                        animated(
                          Text(
                            selected?.showsTrial ?? false ? l10n.paywall_select_plan_trial : l10n.paywall_select_plan,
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
                                onTap: () => presenter.select(visible[i]),
                              ),
                              5 + i,
                            ),
                            const UISpace.vert(12),
                          ],
                        if (selected != null) ...[
                          const UISpace.vert(4),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: _TrialLine(key: ValueKey(selected.id), package: selected),
                          ),
                        ],
                        const UISpace.vert(20),
                        _Footer(
                          enabled: !busy,
                          onRestore: presenter.restore,
                          restoring: paywall.phase == PaywallPhase.restoring,
                        ),
                        const UISpace.vert(12),
                        if (selected != null) _LegalText(package: selected),
                      ],
                    ),
                  ),
                ),
                _BottomBar(
                  package: selected,
                  busy: paywall.phase == PaywallPhase.purchasing,
                  disabled: busy || selected == null,
                  onTap: selected == null ? null : () => presenter.purchase(selected),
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

  static (String, String) _header(AppLocale l10n, PaywallContext ctx) => switch (ctx) {
        PaywallContext.duaWall => (l10n.paywall_title_dua_wall, l10n.paywall_subtitle_dua_wall),
        PaywallContext.reciter => (l10n.paywall_title_reciter, l10n.paywall_subtitle_reciter),
        PaywallContext.family => (l10n.paywall_title_family, l10n.paywall_subtitle_family),
        PaywallContext.widget => (l10n.paywall_title_widget, l10n.paywall_subtitle_widget),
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

  @override
  Widget build(BuildContext context) {
    final image = Assets.images.premiumLantern.image(height: 230, filterQuality: FilterQuality.medium);
    if (reduceMotion) return image;
    // Gentle swing around the hanging point + soft glow.
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 180,
          height: 180,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              UIColorsToken.yellow.withValues(alpha: 0.25),
              UIColorsToken.yellow.withValues(alpha: 0),
            ]),
          ),
        ).animate(onPlay: (c) => c.repeat(reverse: true)).scaleXY(begin: 0.85, end: 1.1, duration: 1800.ms),
        image
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .rotate(begin: -0.008, end: 0.008, alignment: Alignment.topCenter, duration: 2400.ms, curve: Curves.easeInOut),
      ],
    );
  }
}

class _TrialLine extends ConsumerWidget {
  const _TrialLine({super.key, required this.package});
  final PaywallPackageModel package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final price = '${package.priceString}${periodSuffix(l10n, package.period)}';
    final String text;
    if (package.showsTrial) {
      text = l10n.paywall_trial_then(package.trialDays ?? 7, price);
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
  const _BottomBar({required this.package, required this.busy, required this.disabled, required this.onTap});

  final PaywallPackageModel? package;
  final bool busy;
  final bool disabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final trial = package?.showsTrial ?? false;
    final button = UIButton.primary(
      label: trial ? l10n.paywall_cta_start_trial(package?.trialDays ?? 7) : l10n.paywall_cta_continue,
      fullWidth: true,
      isBusy: busy,
      onTap: disabled ? null : onTap,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(kPageHorzPadding, 12, kPageHorzPadding, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [UIColorsToken.bgPrimary.withValues(alpha: 0), UIColorsToken.bgPrimary],
          stops: const [0, 0.35],
        ),
      ),
      child: Column(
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
      ),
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

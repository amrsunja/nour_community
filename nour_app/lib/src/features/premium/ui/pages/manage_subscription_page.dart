import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/app_store_name.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/url_launcher_service.dart';

import '../../data/models/premium_status_model.dart';
import '../../data/premium_repo.dart';
import '../../domain/premium_features.dart';
import '../state_management/paywall_provider.dart';
import '../state_management/premium_provider.dart';

/// Settings → Subscription (03 §7.7): plan, renewal / expiry, trial end,
/// billing problem, source (own / family), Manage · Restore · See plans.
@RoutePage()
class ManageSubscriptionPage extends HookConsumerWidget {
  const ManageSubscriptionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final nav = ref.read(navigationServicesProvider);
    final premium = ref.watch(premiumProvider);
    final isPremium = ref.watch(isPremiumProvider);
    final canSell = ref.watch(canSellPremiumProvider);
    final familyEnabled = ref.watch(familyEnabledProvider);
    final status = premium.status;
    // Restore shares the paywall presenter (same flow, settings context).
    final restorePresenter = ref.read(paywallProvider(PaywallContext.settings).notifier);
    final restoreState = ref.watch(paywallProvider(PaywallContext.settings));

    useEffect(() {
      ref.read(premiumProvider.notifier).refresh();
      final sub = restorePresenter.singleEvents.listen((e) {
        if (e is PaywallConfirmedEvent && context.mounted) nav.toPremiumWelcome(plan: e.plan);
      });
      return sub.cancel;
    }, const []);

    final locale = Localizations.localeOf(context).toLanguageTag();
    String date(DateTime d) => DateFormat.yMMMMd(locale).format(d.toLocal());

    final planName = switch (status.plan) {
      'premium_annual' => l10n.paywall_offer_annual,
      'premium_monthly' => l10n.paywall_offer_monthly,
      'family_annual' || 'family_monthly' => l10n.paywall_offer_family,
      _ => l10n.premium_badge,
    };

    final lines = <String>[];
    final exp = status.expiresAt;
    if (isPremium) {
      if (status.source == PremiumSource.family) {
        lines.add(l10n.settings_subscription_family_source(status.familyOwnerName ?? l10n.family_owner_fallback));
      } else if (exp != null) {
        if (status.isTrial) {
          lines.add(l10n.settings_subscription_trial_ends(date(exp)));
        } else if (status.willRenew == false) {
          lines.add(l10n.settings_subscription_ends_on(date(exp)));
        } else {
          lines.add(l10n.settings_subscription_renews_on(date(exp)));
        }
      }
    }

    Future<void> openManagement() async {
      final url = status.managementUrl ?? await ref.read(premiumRepoProvider).storeManagementUrl();
      await UrlLauncherService.openExternal(url ?? storeSubscriptionsUrl());
    }

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UIAppBar(title: l10n.settings_subscription_title, onBack: () => context.router.maybePop()),
          Expanded(
            child: UIRefreshIndicator(
              onRefresh: () => ref.read(premiumProvider.notifier).refresh(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(kPageHorzPadding, 12, kPageHorzPadding, 32),
                children: [
                  UIGradientCard(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Assets.images.premiumCrown.image(width: 44, height: 44),
                        const UISpace.horz(14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isPremium ? 'Nour Premium · $planName' : l10n.settings_subscription_free,
                                style: typo.inter.title.copyWith(color: UIColorsToken.white),
                              ),
                              for (final line in lines) ...[
                                const UISpace.vert(4),
                                Text(line, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph)),
                              ],
                              if (premium.fromCache) ...[
                                const UISpace.vert(4),
                                Text(l10n.settings_subscription_offline,
                                    style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textYellowDarker)),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isPremium && status.billingIssue) ...[
                    const UISpace.vert(12),
                    _Notice(
                      text: l10n.premium_billing_issue,
                      action: l10n.settings_subscription_update_payment,
                      onTap: openManagement,
                    ),
                  ],
                  if (isPremium && status.source == PremiumSource.own && status.isInFamily && !status.isFamilyOwner) ...[
                    const UISpace.vert(12),
                    _Notice(text: l10n.settings_subscription_double_payment, action: null, onTap: null),
                  ],
                  const UISpace.vert(24),
                  if (status.source == PremiumSource.own || status.managementUrl != null)
                    _Action(
                      icon: Icons.manage_accounts_outlined,
                      label: l10n.settings_subscription_manage,
                      onTap: openManagement,
                    ),
                  _Action(
                    icon: Icons.restore,
                    label: l10n.paywall_restore,
                    busy: restoreState.phase == PaywallPhase.restoring || restoreState.phase == PaywallPhase.activating,
                    onTap: restorePresenter.restore,
                  ),
                  if (!isPremium && canSell)
                    _Action(
                      icon: Icons.workspace_premium_outlined,
                      label: l10n.settings_subscription_see_plans,
                      onTap: () => nav.toPaywall(ctx: PaywallContext.settings),
                    ),
                  if (canSell && isPremium && status.source == PremiumSource.own && !status.isFamilyPlan && familyEnabled)
                    _Action(
                      icon: Icons.family_restroom,
                      label: l10n.settings_subscription_upgrade_family,
                      onTap: () => nav.toPaywall(ctx: PaywallContext.family),
                    ),
                  if (familyEnabled)
                    _Action(
                      icon: Icons.groups_2_outlined,
                      label: status.isInFamily ? l10n.family_my_family : l10n.family_join_with_code,
                      onTap: () => status.isInFamily ? nav.toFamilyHub() : nav.toFamilyJoin(entry: 'typed'),
                    ),
                  const UISpace.vert(20),
                  Text(
                    l10n.settings_subscription_store_note(appStoreName),
                    style: typo.inter.smallCaption.copyWith(color: UIColorsToken.white.withValues(alpha: 0.4)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Store subscription settings when no management URL is known yet.
String storeSubscriptionsUrl() => Platform.isIOS
    ? 'https://apps.apple.com/account/subscriptions'
    : 'https://play.google.com/store/account/subscriptions';

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.action, required this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: UIColorsToken.yellow.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: UIColorsToken.yellow.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: UIColorsToken.textYellow, size: 20),
          const UISpace.horz(10),
          Expanded(child: Text(text, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.white))),
          if (action != null) ...[
            const UISpace.horz(8),
            UIButton.textual(label: action, isSmall: true, onTap: onTap, contentColor: UIColorsToken.textYellow),
          ],
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap, this.busy = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: UIGradientCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        reverseGradient: true,
        onTap: busy ? null : onTap,
        child: Row(
          children: [
            Icon(icon, color: UIColorsToken.textYellow, size: 22),
            const UISpace.horz(14),
            Expanded(child: Text(label, style: typo.inter.title.copyWith(color: UIColorsToken.white))),
            busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: UIColorsToken.textYellow))
                : const Icon(Icons.chevron_right, color: UIColorsToken.yellow),
          ],
        ),
      ),
    );
  }
}

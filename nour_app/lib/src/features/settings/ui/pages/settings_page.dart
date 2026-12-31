import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_screens.dart';

/// Settings hub. Lists the configurable preferences as navigation cards. Each
/// card opens a dedicated page that persists its choice immediately (no save).
@RoutePage()
class SettingsPage extends HookConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final analytics = ref.read(analyticsRepoProvider);

    final isMosque = ref.watch(profileProvider.select((p) => p.profile?.isMosqueAccount ?? false));
    final familyEnabled = ref.watch(familyEnabledProvider);
    final inFamily = ref.watch(premiumProvider.select((s) => s.status.isInFamily));
    final canSell = ref.watch(canSellPremiumProvider);
    final isPremium = ref.watch(isPremiumProvider);

    final items = <_SettingsItem>[
      // Premium (03 §7.7) — never for mosque accounts; hidden until Premium is
      // sold, unless the user already has it (kill switch keeps paid access).
      if (!isMosque && (canSell || isPremium))
        _SettingsItem(
          icon: UIIconsToken.icons.heart,
          leading: Assets.images.premiumCrown.image(width: 24, height: 24),
          label: l10n.settings_subscription_title,
          onTap: () {
            analytics.trackButtonClick('subscription', screen: AnalyticsScreens.settings);
            nav.toManageSubscription();
          },
        ),
      if (!isMosque && familyEnabled)
        _SettingsItem(
          icon: UIIconsToken.icons.persons,
          label: inFamily ? l10n.family_my_family : l10n.family_join_with_code,
          onTap: () => inFamily ? nav.toFamilyHub() : nav.toFamilyJoin(entry: 'typed'),
        ),
      _SettingsItem(
        icon: UIIconsToken.icons.volume,
        label: l10n.settings_favorite_reciter,
        onTap: () {
          analytics.trackButtonClick('favorite_reciter',
              screen: AnalyticsScreens.settings);
          nav.toFavoriteReciterSettings();
        },
      ),
      _SettingsItem(
        icon: UIIconsToken.icons.aa,
        label: l10n.settings_language,
        onTap: () {
          analytics.trackButtonClick('language',
              screen: AnalyticsScreens.settings);
          nav.toLanguageSettings();
        },
      ),
      _SettingsItem(
        icon: UIIconsToken.icons.notif,
        label: l10n.push_settings_title,
        onTap: () {
          analytics.trackButtonClick('push_settings',
              screen: AnalyticsScreens.settings);
          nav.toPushSettings();
        },
      ),
    ];

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UIAppBar(
            title: l10n.settings_app,
            onBack: () => context.router.maybePop(),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                kPageHorzPadding,
                12,
                kPageHorzPadding,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                      child: UIAppearAnimation(
                        delay: Duration(milliseconds: 120 + i * 90),
                        offsetY: 16,
                        child: _SettingsCard(item: items[i]),
                      ),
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

class _SettingsItem {
  _SettingsItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.leading,
  });

  final String icon;
  /// Replaces the svg [icon] when set (e.g. the Premium crown).
  final Widget? leading;
  final String label;
  final VoidCallback onTap;
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.item});

  final _SettingsItem item;

  @override
  Widget build(BuildContext context) {
    final theme = UITheme.of(context);

    return UIGradientCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: item.onTap,
      reverseGradient: true,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: UIColorsToken.textYellow.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: item.leading ??
                UIIconsToken.toIcon(
                  item.icon,
                  color: UIColorsToken.textYellow,
                  size: 20,
                ),
          ),
          const UISpace.horz(14),
          Expanded(
            child: Text(
              item.label,
              style: theme.typo.inter.title.copyWith(
                color: UIColorsToken.white,
              ),
            ),
          ),
          const UISpace.horz(8),
          const Icon(
            Icons.chevron_right,
            size: 22,
            color: UIColorsToken.yellow,
          ),
        ],
      ),
    );
  }
}

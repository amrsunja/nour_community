import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_avatar_ring.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/config/app_config.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/routing/app_router.gr.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/url_launcher_service.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/mosques/ui/widgets/my_mosques_sheet.dart';
import 'package:nour/src/features/profile/domain/profile_display_name.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';
import 'package:nour/src/features/profile/ui/widgets/delete_account_sheet.dart';
import 'package:nour/src/features/profile/ui/widgets/profile_avatar.dart';
import 'package:nour/src/features/profile/ui/widgets/profile_menu_row.dart';
import 'package:nour/src/features/profile/ui/widgets/profile_section.dart';

@RoutePage()
class ProfilePage extends HookConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nav = ref.read(navigationServicesProvider);
    final theme = UITheme.of(context);
    final l10n = ref.watch(l10nProvider);

    final profile = ref.watch(profileProvider.select((s) => s.profile));
    final session = ref.watch(authSessionProvider);
    final isLoading = ref.watch(authProvider.select((s) => s.isLoading));
    final isMosqueAccount = profile?.isMosqueAccount ?? false;
    final mosquesEnabled = ref.watch(appConfigProvider.select((c) => c.mosquesEnabled));
    // Covers the whole logout bounce (sign-out + re-authorization), not just
    // authProvider.isLoading, which drops before authorization() finishes.
    final isLoggingOut = useState(false);

    final name = profileDisplayName(l10n, name: profile?.name, isAnonymous: session.isAnonymous);
    // Apple may share neither name nor email: still show the user is connected.
    final handle = _handle(profile?.name, session.email) ??
        (session.isAnonymous ? null : l10n.auth_link_success);

    Future<void> onConnect() => context.router.push(SignInRoute());

    Future<void> onLogout() async {
      if (isLoggingOut.value) return;
      isLoggingOut.value = true;
      try {
        final auth = ref.read(authProvider.notifier);
        if (!await auth.logout()) return;

        ref.read(navigationServicesProvider).toWelcome();
      } finally {
        if (context.mounted) isLoggingOut.value = false;
      }
    }

    Future<void> onDeleteAccount() async {
      final confirmed = await DeleteAccountSheet.show(context);
      if (confirmed != true) return;

      final auth = ref.read(authProvider.notifier);
      final ok = await auth.deleteUser();
      if (!ok) return;

      // No session any more: start over from Welcome (a fresh anonymous
      // session is created only when "worshipper" is picked again).
      ref.read(navigationServicesProvider).toWelcome();
    }

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UIAppBar(
            onBack: () => context.router.maybePop(),
            title: l10n.profile_title,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                kPageHorzPadding,
                16,
                kPageHorzPadding,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ---------- Identity ----------
                  // Extra top room so the Premium ring's glow isn't
                  // clipped by the scroll view.
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Center(
                      child: PremiumAvatarRing(
                        avatarSize: 100,
                        child: ProfileAvatar(
                          initial: name.isNotEmpty ? name[0] : '?',
                        ),
                      ),
                    ),
                  ),
                  const UISpace.vert(16),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: theme.typo.inter.title
                        .copyWith(color: UIColorsToken.white),
                  ),
                  if (handle != null) ...[
                    const UISpace.vert(4),
                    Text(
                      handle,
                      textAlign: TextAlign.center,
                      style: theme.typo.inter.bodyMedium
                          .copyWith(color: UIColorsToken.textParagraph),
                    ),
                  ],

                  // ---------- Connect (anonymous only) ----------
                  if (session.isAnonymous) ...[
                    const UISpace.vert(24),
                    UIButton.primary(
                      label: l10n.profile_connect_account,
                      fullWidth: true,
                      isBusy: isLoading,
                      onTap: onConnect,
                    ),
                  ],

                  const UISpace.vert(28),

                  // ---------- Admin (only when profiles.is_admin = true) ----------
                  if (profile?.isAdmin == true) ...[
                    _AdminPanelCard(
                      title: l10n.admin_panel_title,
                      subtitle: l10n.admin_panel_subtitle,
                      onTap: () => nav.toAdminDashboard(),
                    ),
                    const UISpace.vert(24),
                  ],

                  // ---------- Mosque account: back to the dashboard ----------
                  if (isMosqueAccount) ...[
                    _AdminPanelCard(
                      title: l10n.mosque_admin_panel_title,
                      subtitle: l10n.mosque_admin_panel_subtitle,
                      onTap: () => nav.toMosqueAdminOrReview(),
                    ),
                    const UISpace.vert(24),
                  ],

                  // ---------- Journey ----------
                  ProfileSection(
                    title: l10n.profile_journey,
                    children: [
                      ProfileMenuRow(
                        icon: Icons.emoji_events_outlined,
                        label: l10n.profile_statistics,
                        onTap: () => nav.toProfileStatistics(),
                      ),
                      ProfileMenuRow(
                        icon: Icons.favorite_border,
                        label: l10n.profile_favourites,
                        onTap: () => nav.toFavorites(),
                      ),
                      if (!isMosqueAccount) ...[
                        ProfileMenuRow(
                          icon: Icons.volunteer_activism_outlined,
                          label: l10n.profile_my_donations,
                          onTap: () => nav.toMyDonations(),
                        ),
                        if (mosquesEnabled)
                          ProfileMenuRow(
                            icon: Icons.mosque_outlined,
                            label: l10n.profile_my_mosques,
                            onTap: () => MyMosquesSheet.show(context),
                          ),
                        // Family Pack (05 §6.2): "My family".
                        if (ref.watch(familyEnabledProvider))
                          ProfileMenuRow(
                            icon: Icons.groups_2_outlined,
                            label: l10n.family_my_family,
                            onTap: () => nav.toFamilyHub(),
                          ),
                        // Hidden until Premium is sold, unless already Premium.
                        if (ref.watch(canSellPremiumProvider) || ref.watch(isPremiumProvider))
                          ProfileMenuRow(
                            icon: Icons.workspace_premium_outlined,
                            label: l10n.settings_subscription_title,
                            onTap: () => nav.toManageSubscription(),
                          ),
                      ],
                    ],
                  ),
                  const UISpace.vert(24),

                  // ---------- Preferences ----------
                  ProfileSection(
                    title: l10n.profile_preferences,
                    children: [
                      ProfileMenuRow(
                        icon: Icons.history,
                        label: l10n.profile_reminders,
                        onTap: () => nav.toRemindersSettings(),
                      ),
                      ProfileMenuRow(
                        icon: Icons.settings_outlined,
                        label: l10n.profile_settings,
                        onTap: () => nav.toSettings(),
                      ),
                      ProfileMenuRow(
                        icon: Icons.notifications_none,
                        label: l10n.push_settings_title,
                        onTap: () => nav.toPushSettings(),
                      ),
                      /*ProfileMenuRow(
                        icon: Icons.menu_book_outlined,
                        label: l10n.profile_reading_preferences,
                        onTap: () {},
                      ),
                      */
                    ],
                  ),
                  const UISpace.vert(24),

                  // ---------- Nour: info, support, legal (nour-community.com) ----------
                  ProfileSection(
                    title: l10n.profile_section_nour,
                    children: [
                      ProfileMenuRow(
                        icon: Icons.info_outline,
                        label: l10n.profile_about,
                        onTap: () => nav.toWebView(url: kAboutSawmUrl, title: l10n.profile_about),
                      ),
                      ProfileMenuRow(
                        icon: Icons.help_outline,
                        label: l10n.profile_help_support,
                        onTap: () => UrlLauncherService.sendEmail(
                          kSupportEmail,
                          subject: kSupportSubject,
                        ),
                      ),
                      for (final (icon, label, url) in [
                        (Icons.groups_outlined, l10n.profile_community_guidelines, kCommunityGuidelinesUrl),
                        (Icons.privacy_tip_outlined, l10n.profile_privacy_policy, kPrivacyPolicyUrl),
                        (Icons.description_outlined, l10n.profile_terms_of_use, kTermsOfUseUrl),
                        (Icons.receipt_long_outlined, l10n.profile_subscription_terms, kSubscriptionTermsUrl),
                        (Icons.volunteer_activism_outlined, l10n.profile_donation_terms, kDonationTermsUrl),
                        (Icons.dns_outlined, l10n.profile_subprocessors, kSubprocessorsUrl),
                        (Icons.gavel_outlined, l10n.profile_legal_notice, kLegalNoticeUrl),
                      ])
                        ProfileMenuRow(
                          icon: icon,
                          label: label,
                          onTap: () => nav.toWebView(url: url, title: label),
                        ),
                    ],
                  ),
                  const UISpace.vert(24),

                  // ---------- Account ----------
                  ProfileSection(
                    title: l10n.profile_account,
                    children: [
                      ProfileMenuRow(
                        icon: Icons.person_outline,
                        label: l10n.profile_account_information,
                        onTap: () => nav.toAccountInformation(),
                      ),
                      // Logout only applies to a permanent (connected) account.
                      if (!session.isAnonymous)
                        ProfileMenuRow(
                          icon: Icons.logout,
                          label: l10n.profile_logout,
                          isBusy: isLoggingOut.value,
                          onTap: onLogout,
                        ),
                      // Delete is offered for BOTH anonymous and permanent
                      // accounts: App Store Guideline 5.1.1(v) requires in-app
                      // account deletion for any app that creates accounts —
                      // anonymous sessions included. delete_account() removes
                      // the caller's auth.users row (cascades all owned data);
                      // it works for anonymous users since they hold the
                      // `authenticated` role and a non-null auth.uid().
                      ProfileMenuRow(
                        icon: Icons.delete_outline,
                        label: l10n.profile_delete_account,
                        onTap: onDeleteAccount,
                      ),
                    ],
                  ),

                  const UISpace.vert(30),
                  Center(
                    child: Text(
                      '$kAppName - ${AppConfig.shared.appVersion}',
                      style: theme.typo.inter.bodySmall.copyWith(color: UIColorsToken.yellow.withValues(alpha: 0.3)),
                    ),
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// `@local` from the linked email, otherwise a slug of the display name,
  /// otherwise null (renders nothing).
  String? _handle(String? name, String? email) {
    if (email != null && email.contains('@')) {
      return '@${email.split('@').first}';
    }
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final slug = trimmed.toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    return '@$slug';
  }
}

/// Prominent entry point to the admin donations/payments tools. Rendered only
/// when the profile has `is_admin = true`.
class _AdminPanelCard extends StatelessWidget {
  const _AdminPanelCard({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = UITheme.of(context);
    return UICard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      disableBorder: true,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: UIColorsToken.textYellow.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.admin_panel_settings_outlined,
              color: UIColorsToken.textYellow,
            ),
          ),
          const UISpace.horz(14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.typo.inter.title
                      .copyWith(color: UIColorsToken.white),
                ),
                const UISpace.vert(2),
                Text(
                  subtitle,
                  style: theme.typo.inter.bodySmall
                      .copyWith(color: UIColorsToken.textParagraph),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right,
            color: UIColorsToken.textParagraph,
          ),
        ],
      ),
    );
  }
}

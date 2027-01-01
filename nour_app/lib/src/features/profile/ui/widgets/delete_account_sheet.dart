import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/app_store_name.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/premium/data/models/premium_status_model.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';

/// Destructive confirmation sheet for permanent account deletion.
///
/// Returns `true` when the user confirms, `false`/`null` otherwise. Mirrors the
/// avatar-remove confirmation style but uses a red confirm action to signal the
/// irreversible nature of the operation.
class DeleteAccountSheet extends ConsumerWidget {
  const DeleteAccountSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return UIBottomSheet.show<bool>(
      context: context,
      backgroundColor: UIColorsToken.bgPrimary,
      isDismissible: true,
      isScrollControlled: true,
      builder: (_) => const DeleteAccountSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = UITheme.of(context);
    final l10n = AppLocale.of(context);
    // Apple requires telling users their store subscription is NOT cancelled
    // by deleting the account (02 R8.2). Family owners also dissolve the group.
    final status = ref.watch(premiumProvider.select((s) => s.status));
    final ownSubscription = ref.watch(isPremiumProvider) &&
        status.source == PremiumSource.own &&
        status.willRenew != false;
    // The Apple sheet shown next must not look like a way to cancel. Off iOS
    // there is no such sheet: the user removes the access themselves.
    final isAppleAccount = ref.watch(authSessionProvider.select((s) => s.isAppleAccount));

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 20),
            Text(
              l10n.profile_delete_account_title,
              style: theme.typo.inter.title.copyWith(color: UIColorsToken.red),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.profile_delete_account_message,
              style: theme.typo.inter.bodyMedium
                  .copyWith(color: UIColorsToken.textParagraph),
            ),
            if (isAppleAccount) ...[
              const SizedBox(height: 12),
              Text(
                Platform.isIOS ? l10n.profile_delete_apple_notice : l10n.profile_delete_apple_manual,
                style: theme.typo.inter.bodySmall
                    .copyWith(color: UIColorsToken.textParagraph),
              ),
            ],
            if (ownSubscription) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: UIColorsToken.yellow.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: UIColorsToken.yellow.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.isFamilyOwner
                          ? l10n.profile_delete_subscription_warning_family(appStoreName)
                          : l10n.profile_delete_subscription_warning(appStoreName),
                      style: theme.typo.inter.bodySmall.copyWith(color: UIColorsToken.white),
                    ),
                    UIButton.textual(
                      label: l10n.settings_subscription_manage,
                      isSmall: true,
                      onTap: () {
                        Navigator.of(context).pop(false);
                        ref.read(navigationServicesProvider).toManageSubscription();
                      },
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            UIButton.primary(
              label: l10n.profile_delete_account_confirm,
              fullWidth: true,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 8),
            UIButton.textual(
              label: l10n.profile_delete_account_cancel,
              fullWidth: true,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}

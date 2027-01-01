import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/family/data/family_repo.dart';

import '../../data/models/premium_status_model.dart';
import '../../data/premium_repo.dart';
import '../../domain/premium_features.dart';
import '../state_management/premium_provider.dart';

/// One-time Premium notices, mounted on the authenticated HomePage.
///
/// * Family member whose owner's Family Pack ended (05 §2 `member_inactive`,
///   04 §5.4): "Karim's Family Pack has ended" → Get Premium / Leave family.
///   Shown once per group (key `family_ended:<groupId>`).
void usePremiumNotices(BuildContext context, WidgetRef ref) {
  final status = ref.watch(premiumProvider.select((s) => s.status));
  final loading = ref.watch(premiumProvider.select((s) => s.isLoading || s.fromCache));

  useEffect(() {
    if (loading) return null;
    final groupId = status.familyGroupId;
    final memberLostAccess = groupId != null &&
        !status.isFamilyOwner &&
        status.source == PremiumSource.none &&
        !status.isPremium;
    if (!memberLostAccess) return null;

    final key = 'family_ended:$groupId';
    final repo = ref.read(premiumRepoProvider);
    repo.wasNoticeShown(key).then((shown) async {
      if (shown || !context.mounted) return;
      await repo.markNoticeShown(key);
      if (!context.mounted) return;
      await _FamilyEndedSheet.show(context, ref, status.familyOwnerName);
    });
    return null;
  }, [status.familyGroupId, status.source, loading]);
}

abstract final class _FamilyEndedSheet {
  static Future<void> show(BuildContext context, WidgetRef ref, String? ownerName) {
    final l10n = ref.read(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final canSell = ref.read(canSellPremiumProvider);
    return UIBottomSheet.show<void>(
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
                Assets.images.premiumStar.image(height: 90),
                const UISpace.vert(16),
                Text(
                  l10n.premium_ended_title(ownerName ?? l10n.family_owner_fallback),
                  textAlign: TextAlign.center,
                  style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white),
                ),
                const UISpace.vert(8),
                Text(
                  l10n.premium_ended_desc,
                  textAlign: TextAlign.center,
                  style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
                ),
                const UISpace.vert(24),
                if (canSell)
                  UIButton.primary(
                    label: l10n.premium_get_premium,
                    fullWidth: true,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      nav.toPaywall(ctx: PaywallContext.family);
                    },
                  ),
                UIButton.textual(
                  label: l10n.family_leave,
                  fullWidth: true,
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    final res = await ref.read(familyRepoProvider).leave();
                    res.when(
                      (_) => ref.read(premiumProvider.notifier).refresh(allowSync: false),
                      (f) => ref.read(appEventProvider).send(ShowErrorEvent(f)),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_widgets.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models/family_member_model.dart';
import '../../data/models/family_overview_model.dart';
import '../state_management/family_leaderboard_provider.dart';
import '../state_management/family_provider.dart';
import '../widgets/family_decor.dart';
import '../widgets/family_goal_card.dart';
import '../widgets/family_invite_sheet.dart';
import '../widgets/family_leaderboard.dart';
import '../widgets/family_member_card.dart';
import '../widgets/family_seats_row.dart';

/// Family hub (05 §2, §6, §7, Figma "Family plan"). One page for every state:
/// no family (free / solo), owner (active / full / inactive), member
/// (active / inactive). Refreshes on open, pull, resume and every 60 s.
@RoutePage()
class FamilyHubPage extends HookConsumerWidget {
  const FamilyHubPage({super.key, @QueryParam('invite') this.openInvite = false});

  /// Opens the invite sheet once loaded (welcome screen "Invite my family").
  final bool openInvite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final presenter = ref.read(familyProvider.notifier);
    final state = ref.watch(familyProvider);
    final hubState = ref.watch(familyHubStateProvider);
    final overview = state.overview;
    final invitedOnce = useRef(false);

    Future<void> refresh() async {
      await presenter.load(silent: true);
      if (ref.read(familyProvider).overview?.inFamily ?? false) {
        await ref.read(familyLeaderboardProvider.notifier).refresh();
      }
    }

    useEffect(() {
      // Deferred: effects run during build, and load() writes provider state
      // synchronously before its first await. Writing then throws.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) presenter.load();
      });
      final t = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
      return t.cancel;
    }, const []);
    useOnAppLifecycleStateChange((_, s) {
      if (s == AppLifecycleState.resumed) refresh();
    });

    useEffect(() {
      if (hubState == FamilyHubState.loading) return null;
      ref.read(analyticsRepoProvider).trackFamily(AnalyticsEvents.familyHubViewed, {'role': overview?.myRole?.name ?? 'none', 'state': hubState.name});
      if (openInvite && !invitedOnce.value && hubState == FamilyHubState.ownerActive) {
        invitedOnce.value = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) FamilyInviteSheet.show(context, initial: overview?.latestInvite);
        });
      }
      return null;
    }, [hubState]);

    final title = overview?.group?.name ?? l10n.family_my_family;

    // No SafeArea: the page runs to the bottom edge. UIAppBar keeps the top
    // inset; scroll views add the bottom inset to their padding.
    return UIGradientLinedScaffold(
      safeArea: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UIAppBar(
            title: title,
            onBack: () => context.router.maybePop(),
            leadingIcons: [
              if (overview?.isOwner ?? false)
                UITap(
                  onTap: () => _ownerMenu(context, ref, overview!),
                  child: const SizedBox(width: 40, height: 40, child: Icon(Icons.more_horiz, color: UIColorsToken.yellow)),
                ),
            ],
          ),
          if (state.isOffline)
            Center(
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: familyCardDecoration(radius: 20),
                child: Text(l10n.family_offline_chip, style: UITheme.of(context).typo.inter.smallCaption.copyWith(color: UIColorsToken.textYellow)),
              ),
            ),
          Expanded(
            child: UIRefreshIndicator(
              onRefresh: refresh,
              child: switch (hubState) {
                FamilyHubState.loading => const _Skeleton(),
                FamilyHubState.noFamilyFree ||
                FamilyHubState.noFamilySolo => _NoFamily(solo: hubState == FamilyHubState.noFamilySolo, failed: state.failed, onRetry: presenter.load),
                _ => _InFamily(overview: overview!, hubState: hubState),
              },
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _ownerMenu(BuildContext context, WidgetRef ref, FamilyOverviewModel overview) async {
    final l10n = ref.read(l10nProvider);
    final action = await UIBottomSheet.show<String>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: UIColorsToken.textYellow),
              title: Text(l10n.family_rename, style: const TextStyle(color: UIColorsToken.white)),
              onTap: () => Navigator.of(ctx).pop('rename'),
            ),
            ListTile(
              leading: const Icon(Icons.manage_accounts_outlined, color: UIColorsToken.textYellow),
              title: Text(l10n.settings_subscription_title, style: const TextStyle(color: UIColorsToken.white)),
              onTap: () => Navigator.of(ctx).pop('subscription'),
            ),
            ListTile(
              leading: const Icon(Icons.group_off_outlined, color: UIColorsToken.red),
              title: Text(l10n.family_dissolve, style: const TextStyle(color: UIColorsToken.red)),
              onTap: () => Navigator.of(ctx).pop('dissolve'),
            ),
            const UISpace.vert(8),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'rename':
        final name = await _askName(context, ref, overview.group?.name);
        if (name != null) await ref.read(familyProvider.notifier).rename(name);
      case 'subscription':
        ref.read(navigationServicesProvider).toManageSubscription();
      case 'dissolve':
        final ok = await _confirm(context, ref, l10n.family_dissolve_confirm_title, l10n.family_dissolve_confirm_desc, l10n.family_dissolve);
        if (ok) await ref.read(familyProvider.notifier).dissolve();
    }
  }

  static Future<String?> _askName(BuildContext context, WidgetRef ref, String? current) {
    final l10n = ref.read(l10nProvider);
    final controller = TextEditingController(text: current ?? '');
    return UIBottomSheet.show<String>(
      context: context,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(24, 12, 24, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.family_rename, style: UITheme.of(ctx).typo.inter.title.copyWith(color: UIColorsToken.white)),
            const UISpace.vert(16),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 40,
              style: const TextStyle(color: UIColorsToken.white),
              decoration: InputDecoration(
                hintText: l10n.family_rename_hint,
                filled: true,
                fillColor: UIColorsToken.bgSurface,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            const UISpace.vert(12),
            UIButton.primary(label: l10n.common_save, fullWidth: true, onTap: () => Navigator.of(ctx).pop(controller.text)),
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirm(BuildContext context, WidgetRef ref, String title, String desc, String cta) async {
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
                title,
                textAlign: TextAlign.center,
                style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white),
              ),
              const UISpace.vert(8),
              Text(
                desc,
                textAlign: TextAlign.center,
                style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
              ),
              const UISpace.vert(24),
              UIButton.primary(label: cta, fullWidth: true, onTap: () => Navigator.of(ctx).pop(true)),
              UIButton.textual(label: l10n.common_cancel, fullWidth: true, onTap: () => Navigator.of(ctx).pop(false)),
            ],
          ),
        ),
      );
    },
  );
  return res ?? false;
}

class _InFamily extends ConsumerWidget {
  const _InFamily({required this.overview, required this.hubState});
  final FamilyOverviewModel overview;
  final FamilyHubState hubState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final nav = ref.read(navigationServicesProvider);
    final presenter = ref.read(familyProvider.notifier);
    final busy = ref.watch(familyProvider.select((s) => s.busyAction));
    final canSell = ref.watch(canSellPremiumProvider);
    final premium = ref.watch(premiumProvider.select((s) => s.status));
    final group = overview.group!;
    final isOwner = overview.isOwner;
    final owner = group.ownerName ?? l10n.family_owner_fallback;
    final inactive = hubState == FamilyHubState.ownerInactive || hubState == FamilyHubState.memberInactive;
    final full = hubState == FamilyHubState.ownerFull;

    void invite() => FamilyInviteSheet.show(context, initial: overview.latestInvite);

    var step = 0;
    Widget enter(Widget w) => familyEnter(context, w, step++);

    final members = overview.members;
    final ajrToday = members.fold<int>(0, (a, m) => a + m.ajrToday);
    final activeToday = members.where((m) => m.ajrToday > 0 || m.today.dhikrDone || m.today.quickActionDone).length;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: EdgeInsets.fromLTRB(kPageHorzPadding, 0, kPageHorzPadding, 48 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---- State banners ----
          if (hubState == FamilyHubState.ownerInactive)
            _Banner(
              text: l10n.family_owner_inactive,
              action: canSell ? l10n.family_renew : null,
              onTap: () => nav.toPaywall(ctx: PaywallContext.family),
            )
          else if (hubState == FamilyHubState.memberInactive)
            _Banner(
              text: l10n.premium_ended_title(owner),
              action: canSell ? l10n.premium_get_premium : null,
              onTap: () => nav.toPaywall(ctx: PaywallContext.family),
            )
          else if (isOwner && group.billingIssue)
            _Banner(text: l10n.premium_billing_issue, action: l10n.settings_subscription_update_payment, onTap: nav.toManageSubscription),
          if (!isOwner && premium.source.name == 'own') ...[
            const UISpace.vert(8),
            _Banner(text: l10n.settings_subscription_double_payment, action: l10n.settings_subscription_manage, onTap: nav.toManageSubscription),
          ],

          // ---- Hero: star, title, seats ----
          Stack(
            clipBehavior: Clip.none,
            children: [
              const Positioned(left: -kPageHorzPadding, right: -kPageHorzPadding, top: 0, bottom: 40, child: FamilyFloatingStars()),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: FamilyHeroStar()),
                  enter(
                    Text(
                      isOwner ? l10n.family_hub_owner_title : l10n.family_hub_member_title(owner),
                      textAlign: TextAlign.center,
                      style: typo.inter.display.copyWith(color: UIColorsToken.white, height: 1.15),
                    ),
                  ),
                  const UISpace.vert(10),
                  enter(
                    Center(
                      child: _SeatsPill(used: group.seatsUsed, total: group.seatsTotal),
                    ),
                  ),
                  const UISpace.vert(26),
                  FamilySeatsRow(
                    members: members,
                    pendingInvites: isOwner ? overview.pendingInvites.length : 0,
                    onInvite: isOwner && !inactive && !full ? invite : null,
                  ),
                ],
              ),
            ],
          ),
          // Hidden once the Family plan lapsed: the owner can't invite anyone.
          if (isOwner && !inactive) ...[
            const UISpace.vert(24),
            enter(
              UIButton.primary(
                label: full ? l10n.family_full_label : l10n.family_invite_cta,
                assetIcon: full ? null : UIIconsToken.icons.share,
                iconAxis: UIButtonIconAxis.leading,
                fullWidth: true,
                isBusy: busy == 'invite',
                onTap: full || busy != null ? null : invite,
              ),
            ),
          ],

          // ---- Today's family stats ----
          // Progress (stats, members, top 5, goals) is hidden once the
          // Family plan lapsed: the banner above says how to renew.
          if (!inactive) ...[
            const UISpace.vert(16),
            enter(
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _StatTile(value: ajrToday, prefix: '+', label: l10n.family_stats_ajr_today, ajrIcon: true),
                    ),
                    const UISpace.horz(12),
                    Expanded(
                      child: _StatTile(value: activeToday, suffix: '/${members.length}', label: l10n.family_stats_active_today),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // ---- Pending invites (owner) ----
          if (isOwner && overview.pendingInvites.isNotEmpty) ...[
            FamilySectionTitle(title: l10n.family_pending_invites),
            for (final inv in overview.pendingInvites)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 10),
                  decoration: familyCardDecoration(radius: 14),
                  child: Row(
                    children: [
                      Text(_formatCode(inv.code), style: typo.inter.title.copyWith(color: UIColorsToken.textYellow, letterSpacing: 2)),
                      const UISpace.horz(10),
                      Expanded(
                        child: Text(formatRemaining(inv.remaining, l10n), style: typo.inter.caption.copyWith(color: UIColorsToken.textParagraph)),
                      ),
                      UIButton.textual(label: l10n.family_invite_revoke, isSmall: true, onTap: busy != null ? null : () => presenter.revokeInvite(inv.id)),
                    ],
                  ),
                ),
              ),
          ],

          // ---- Members' progress ----
          if (!inactive) ...[
            enter(FamilySectionTitle(title: l10n.family_progress_title)),
            for (final m in members) ...[
              enter(FamilyMemberCard(member: m, onMore: isOwner && !m.isOwner ? () => _memberMenu(context, ref, m) : null)),
              const UISpace.vert(10),
            ],

            // ---- Top 5 ----
            enter(FamilySectionTitle(title: l10n.family_leaderboard_title)),
            enter(const FamilyLeaderboard()),

            // ---- Goals ----
            FamilySectionTitle(
              title: l10n.family_goals_title,
              trailing: isOwner && overview.activeGoals.where((g) => g.isActive).length < 3
                  ? UIButton.textual(
                      label: l10n.family_goal_new,
                      isSmall: true,
                      onTap: () => FamilyGoalCreateSheet.show(
                        context,
                        members: group.seatsUsed,
                        active: {for (final g in overview.activeGoals.where((g) => g.isActive)) g.kind},
                      ),
                    )
                  : null,
            ),
            if (overview.activeGoals.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: familyCardDecoration(),
                child: Text(
                  isOwner ? l10n.family_goals_empty_owner : l10n.family_goals_empty_member,
                  textAlign: TextAlign.center,
                  style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
                ),
              )
            else
              for (final g in overview.activeGoals) ...[FamilyGoalCard(goal: g, canCancel: isOwner), const UISpace.vert(10)],
          ],

          // ---- Leave (members) ----
          if (!isOwner) ...[
            const UISpace.vert(32),
            UIButton.textual(
              label: l10n.family_leave,
              fullWidth: true,
              contentColor: UIColorsToken.red,
              isBusy: busy == 'leave',
              onTap: busy != null
                  ? null
                  : () async {
                      final ok = await _confirm(context, ref, l10n.family_leave_confirm_title(owner), l10n.family_leave_confirm_desc, l10n.family_leave);
                      if (ok) await presenter.leave();
                    },
            ),
          ],
        ],
      ),
    );
  }

  static String _formatCode(String c) => c.length == 6 ? '${c.substring(0, 3)}-${c.substring(3)}' : c;

  static Future<void> _memberMenu(BuildContext context, WidgetRef ref, FamilyMemberModel m) async {
    final l10n = ref.read(l10nProvider);
    final name = m.name ?? l10n.family_member_fallback;
    final ok = await _confirm(context, ref, l10n.family_remove_confirm_title(name), l10n.family_remove_confirm_desc, l10n.family_remove);
    if (ok) await ref.read(familyProvider.notifier).removeMember(m.userId);
  }
}

class _NoFamily extends ConsumerWidget {
  const _NoFamily({required this.solo, required this.failed, required this.onRetry});
  final bool solo;
  final bool failed;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final nav = ref.read(navigationServicesProvider);
    final canSell = ref.watch(canSellPremiumProvider);
    final status = ref.watch(premiumProvider.select((s) => s.status));
    // Owner with an active Family Pack but no group (dissolved) → restart.
    final ownerWithoutGroup = status.isFamilyOwner;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 40 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (failed) ...[
          Text(
            l10n.error_api_family_load_failed,
            textAlign: TextAlign.center,
            style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
          ),
          Center(
            child: UIButton.textual(label: l10n.common_retry, onTap: () => onRetry()),
          ),
          const UISpace.vert(12),
        ],
        SizedBox(
          height: 170,
          child: Stack(
            clipBehavior: Clip.none,
            children: const [
              Positioned(left: -24, right: -24, top: -8, bottom: 0, child: FamilyFloatingStars()),
              Center(child: FamilyHeroStar(size: 110)),
            ],
          ),
        ),
        const UISpace.vert(12),
        Text(
          ownerWithoutGroup ? l10n.family_restart_title : l10n.family_discover_title,
          textAlign: TextAlign.center,
          style: typo.inter.display.copyWith(color: UIColorsToken.white, height: 1.15),
        ),
        const UISpace.vert(8),
        Text(
          ownerWithoutGroup ? l10n.family_restart_desc : l10n.family_discover_desc,
          textAlign: TextAlign.center,
          style: typo.inter.body.copyWith(color: UIColorsToken.textParagraph),
        ),
        const UISpace.vert(24),
        PremiumBenefitsCard(benefits: benefitsFor(PaywallContext.family)),
        const UISpace.vert(24),
        if (ownerWithoutGroup)
          UIButton.primary(
            label: l10n.family_invite_cta,
            fullWidth: true,
            onTap: () async {
              await FamilyInviteSheet.show(context);
              await ref.read(familyProvider.notifier).load(silent: true);
            },
          )
        else if (canSell)
          UIButton.primary(
            label: solo ? l10n.settings_subscription_upgrade_family : l10n.family_discover_cta,
            fullWidth: true,
            onTap: () => nav.toPaywall(ctx: PaywallContext.family),
          ),
        if (solo && canSell) ...[
          const UISpace.vert(8),
          Text(
            l10n.family_upgrade_note,
            textAlign: TextAlign.center,
            style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textParagraph),
          ),
        ],
        const UISpace.vert(8),
        UIButton.textual(
          label: l10n.family_join_with_code,
          fullWidth: true,
          onTap: () => nav.toFamilyJoin(entry: 'typed'),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.action, required this.onTap});
  final String text;
  final String? action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 6, 10),
      margin: const EdgeInsets.only(top: 4),
      decoration: familyCardDecoration(highlight: true, radius: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: typo.inter.bodySmall.copyWith(color: UIColorsToken.white)),
          ),
          if (action != null) UIButton.textual(label: action, isSmall: true, onTap: onTap),
        ],
      ),
    );
  }
}

/// "1/5 members" pill under the title.
class _SeatsPill extends ConsumerWidget {
  const _SeatsPill({required this.used, required this.total});
  final int used;
  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 14, 5),
      decoration: BoxDecoration(
        gradient: UIColorsToken.bgSecondYellow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: UIColorsToken.textYellow.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Assets.images.premiumCrown.image(width: 16, filterQuality: FilterQuality.medium),
          const UISpace.horz(6),
          Text(l10n.family_seats_used(used, total), style: typo.inter.caption.copyWith(color: UIColorsToken.textYellow)),
        ],
      ),
    );
  }
}

/// Glass stat tile with a count-up number.
class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label, this.prefix = '', this.suffix = '', this.ajrIcon = false});
  final int value;
  final String label;
  final String prefix;
  final String suffix;
  final bool ajrIcon;

  @override
  Widget build(BuildContext context) {
    final typo = UITheme.of(context).typo;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: familyCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (ajrIcon) ...[
                Assets.images.illustration5.image(width: 20, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                const UISpace.horz(6),
              ] else ...[
                const Icon(Icons.groups_rounded, size: 20, color: UIColorsToken.textYellow),
                const UISpace.horz(6),
              ],
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value.toDouble()),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Text(
                  '$prefix${v.round()}$suffix',
                  style: typo.inter.largeTitle.copyWith(color: UIColorsToken.textYellow, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const UISpace.vert(2),
          Text(label, maxLines: 2, style: typo.inter.caption.copyWith(color: UIColorsToken.textParagraph)),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: UIColorsToken.bgSurface,
      highlightColor: UIColorsToken.bgTertiaryGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.all(kPageHorzPadding),
        children: [
          const UISpace.vert(40),
          Container(
            height: 220,
            decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(16)),
          ),
          const UISpace.vert(16),
          for (var i = 0; i < 3; i++)
            Container(
              height: 72,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(12)),
            ),
        ],
      ),
    );
  }
}

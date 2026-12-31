import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models/dua_wall_my_dua_model.dart';
import '../state_management/dua_wall_mine_provider.dart';
import '../widgets/dua_wall_sheets.dart';
import '../widgets/dua_wall_widgets.dart';
import 'dua_wall_page.dart';

/// "My duas" (Figma 2516:46804): history, Ameen count, In review badge,
/// edit and delete.
@RoutePage()
class DuaWallMinePage extends ConsumerWidget {
  const DuaWallMinePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final state = ref.watch(duaWallMineProvider);
    final presenter = ref.read(duaWallMineProvider.notifier);
    final profile = ref.watch(profileProvider.select((s) => s.profile));

    Future<void> onEdit(DuaWallMyDuaModel dua) async {
      final saved = await nav.toDuaWallCreate(editing: dua);
      if (saved != null) presenter.replace(saved);
    }

    Future<void> onDelete(DuaWallMyDuaModel dua) async {
      if (await DuaWallSheets.confirmDelete(context)) await presenter.delete(dua.id);
    }

    final Widget body;
    if (state.isLoading && state.items.isEmpty) {
      body = const _MineSkeleton();
    } else if (state.items.isEmpty && state.isOffline) {
      body = Center(child: DuaWallOfflineView(onRetry: presenter.load));
    } else if (state.items.isEmpty && state.failed) {
      body = Center(child: DuaWallErrorView(onRetry: presenter.load));
    } else if (state.items.isEmpty) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.dua_wall_mine_empty_title, textAlign: TextAlign.center, style: context.duaTypo.title),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 231),
              child: Text(
                l10n.dua_wall_mine_empty_subtitle,
                textAlign: TextAlign.center,
                style: context.duaTypo.bodySmall,
              ),
            ),
            const SizedBox(height: 16),
            DuaWallTonalButton(
              label: l10n.dua_wall_share_cta,
              tone: DuaWallButtonTone.yellow,
              icon: duaWallPlusIcon(),
              onTap: () => openDuaWallCreate(context, ref),
            ),
          ],
        ),
      );
    } else {
      body = UIRefreshIndicator(
        onRefresh: presenter.load,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 400) presenter.loadMore();
            return false;
          },
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
            itemCount: state.items.length + (state.isLoadingMore ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 24),
            itemBuilder: (context, i) {
              if (i >= state.items.length) {
                return const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: UIColorsToken.textYellow),
                  ),
                );
              }
              final dua = state.items[i];
              return DuaWallCard(
                key: ValueKey(dua.id),
                author: DuaWallAuthorRow(
                  name: profile?.name,
                  avatarUrl: profile?.avatar,
                  isAnonymous: dua.isAnonymous,
                  time: DuaWallFormat.shortDate(dua.createdAt, l10n),
                ),
                trailing: dua.isUnderReview ? const DuaWallInReviewBadge() : DuaWallAmeenCount(count: dua.ameenCount),
                body: dua.body,
                isDeleting: state.busyId == dua.id,
                onEdit: state.busyId == null ? () => onEdit(dua) : null,
                onDelete: state.busyId == null ? () => onDelete(dua) : null,
              );
            },
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: UIColorsToken.bgPrimary,
      body: SafeArea(
        bottom: false,
        child: UIBackButtonOverlay(
          onBack: () => context.router.maybePop(),
          start: 16,
          top: 10,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: DuaWallHeader(title: l10n.dua_wall_my_duas),
              ),
              const SizedBox(height: 22),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _MineSkeleton extends StatelessWidget {
  const _MineSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: UIColorsToken.bgSurface,
      highlightColor: UIColorsToken.bgTertiaryGreen,
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(height: 24),
        itemBuilder: (_, _) => Container(
          height: 250,
          decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

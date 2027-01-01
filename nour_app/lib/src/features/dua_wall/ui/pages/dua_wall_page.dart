import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/widgets/premium_gate.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models/dua_wall_post_model.dart';
import '../state_management/dua_wall_feed_provider.dart';
import '../widgets/dua_wall_sheets.dart';
import '../widgets/dua_wall_widgets.dart';

/// The Dua Wall (Figma 2516:46540 + "No more duas", "No duas yet", "Offline").
///
/// Everyone can read and say Ameen. Posting is Premium only: the "+" goes
/// through the single [PremiumGate] (teaser → paywall), and the server
/// re-checks Premium and the one-dua-per-day limit.
///
/// [initialDua]: the dua to open on (tapped on the dashboard); the first one
/// when null.
@RoutePage()
class DuaWallPage extends HookConsumerWidget {
  const DuaWallPage({super.key, this.initialDua});

  final DuaWallPostModel? initialDua;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final state = ref.watch(duaWallFeedProvider);
    final presenter = ref.read(duaWallFeedProvider.notifier);
    final isPremium = ref.watch(isPremiumProvider);

    // Before the first page arrives, so the wall opens on the tapped dua.
    useMemoized(() => presenter.openOn(initialDua));

    Future<void> onCreate() => openDuaWallCreate(context, ref);

    final Widget content;
    if (state.isLoading && state.items.isEmpty) {
      content = const _FeedSkeleton();
    } else if (state.items.isEmpty && state.isOffline) {
      content = Center(child: DuaWallOfflineView(onRetry: presenter.load));
    } else if (state.items.isEmpty && state.failed) {
      content = Center(child: DuaWallErrorView(onRetry: presenter.load));
    } else if (state.items.isEmpty) {
      content = Align(
        alignment: const Alignment(0, -0.1),
        child: DuaWallEmptyView(onShare: onCreate),
      );
    } else {
      content = _Feed(
        state: state,
        onPageChanged: presenter.onPageChanged,
        onAmeen: presenter.sayAmeen,
        onReport: (id) async {
          final reason = await DuaWallSheets.report(context);
          if (reason != null) await presenter.report(id, reason);
        },
      );
    }

    return Scaffold(
      backgroundColor: UIColorsToken.bgPrimary,
      body: DuaWallBackground(
        child: SafeArea(
          bottom: false,
          child: UIBackButtonOverlay(
            onBack: () => context.router.maybePop(),
            start: 16,
            top: 10,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: DuaWallHeader(
                    title: l10n.dua_wall_title,
                    trailing: [
                      // No Figma slot: entry to "My duas" for authors.
                      if (isPremium) ...[
                        DuaWallIconButton(
                          semanticLabel: l10n.dua_wall_my_duas,
                          icon: const Icon(Icons.history_rounded, size: 22, color: UIColorsToken.yellow),
                          onTap: nav.toDuaWallMine,
                        ),
                        const SizedBox(width: 16),
                      ],
                      DuaWallIconButton(semanticLabel: l10n.dua_wall_share_cta, icon: duaWallPlusIcon(), onTap: onCreate),
                    ],
                  ),
                ),
                Expanded(child: content),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "+" / "Share a dua": Premium gate → daily-limit check → Create page.
Future<void> openDuaWallCreate(BuildContext context, WidgetRef ref) async {
  final nav = ref.read(navigationServicesProvider);
  await ref
      .read(premiumGateProvider)
      .run(
        context,
        PremiumFeature.duaWallPost,
        onAllowed: () async {
          final status = ref.exists(duaWallFeedProvider) ? ref.read(duaWallFeedProvider).myStatus : null;
          if (status?.postedToday == true) {
            unawaited(ref.read(analyticsRepoProvider).trackDuaWall(AnalyticsEvents.duaWallDailyLimitHit));
            if (!context.mounted) return;
            if (await DuaWallSheets.alreadyPosted(context)) nav.toDuaWallMine();
            return;
          }
          await nav.toDuaWallCreate();
        },
      );
}

// ─────────────────────────────────────────────────────────────────────────────

/// The vertical pager. Built only once duas are loaded, so it starts on the
/// page the presenter chose ([DuaWallFeedState.index]): the tapped dua.
class _Feed extends HookWidget {
  const _Feed({required this.state, required this.onPageChanged, required this.onAmeen, required this.onReport});

  final DuaWallFeedState state;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<String> onAmeen;
  final ValueChanged<String> onReport;

  @override
  Widget build(BuildContext context) {
    final pageController = usePageController(initialPage: state.index);

    return PageView.builder(
      controller: pageController,
      scrollDirection: Axis.vertical,
      itemCount: state.items.length,
      onPageChanged: onPageChanged,
      itemBuilder: (context, i) {
        final dua = state.items[i];
        return _DuaPage(
          key: ValueKey(dua.id),
          dua: dua,
          isLast: i == state.items.length - 1 && !state.hasMore,
          onAmeen: () => onAmeen(dua.id),
          onReport: () => onReport(dua.id),
        );
      },
    );
  }
}

class _DuaPage extends StatelessWidget {
  const _DuaPage({super.key, required this.dua, required this.isLast, required this.onAmeen, required this.onReport});

  final DuaWallPostModel dua;
  final bool isLast;
  final VoidCallback onAmeen;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    final typo = context.duaTypo;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, math.max(24, bottom)),
      child: LayoutBuilder(
        builder: (context, c) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Author + dua text. Long duas scale down instead of overflowing.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: c.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: DuaWallAuthorRow(
                                large: true,
                                name: dua.authorName,
                                avatarUrl: dua.authorAvatarUrl,
                                isAnonymous: dua.isAnonymous,
                                time: DuaWallFormat.timeAgo(dua.createdAt, l10n),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Report (Apple 1.2 requires a visible report action on UGC).
                            DuaWallIconButton(
                              semanticLabel: l10n.dua_wall_report_title,
                              icon: const Icon(Icons.outlined_flag_rounded, size: 16, color: DuaWallColors.whiteLow),
                              onTap: onReport,
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(dua.body, textAlign: TextAlign.center, style: typo.display),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 106),
              _AmeenButton(hasAmeened: dua.hasAmeened, onTap: onAmeen),
              const SizedBox(height: 16),
              DuaWallAmeenCount(count: dua.ameenCount),
              const SizedBox(height: 106),
              if (isLast)
                Column(
                  children: [
                    Text(
                      l10n.dua_wall_end_title,
                      textAlign: TextAlign.center,
                      style: typo.headline.copyWith(color: UIColorsToken.white),
                    ),
                    const SizedBox(height: 4),
                    Text(l10n.dua_wall_end_subtitle, textAlign: TextAlign.center, style: typo.bodySmall),
                  ],
                )
              else
                Opacity(
                  opacity: 0.5,
                  child: Column(
                    children: [
                      UIIconsToken.toIcon(Assets.icons.duaWallChevronsUp, color: UIColorsToken.textParagraph, size: 16),
                      const SizedBox(height: 4),
                      Text(l10n.dua_wall_swipe_hint, style: typo.bodySmall),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// "Button pulse" + "Say Ameen". One Ameen per user and dua (DB primary key).
class _AmeenButton extends HookWidget {
  const _AmeenButton({required this.hasAmeened, required this.onTap});

  final bool hasAmeened;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final tapped = useState(0);

    Widget badge = DuaWallRoundBadge(
      color: hasAmeened ? DuaWallColors.yellowBlur : DuaWallColors.yellowLow,
      border: hasAmeened ? UIColorsToken.yellow : DuaWallColors.yellowLow,
      child: UIIconsToken.toIcon(Assets.icons.duaWallHand, color: UIColorsToken.textYellow, size: 30.345),
    );
    if (!reduceMotion && tapped.value > 0) {
      badge = badge
          .animate(key: ValueKey(tapped.value))
          .scale(begin: const Offset(1, 1), end: const Offset(1.12, 1.12), duration: 140.ms, curve: Curves.easeOut)
          .then()
          .scale(
            begin: const Offset(1, 1),
            end: const Offset(1 / 1.12, 1 / 1.12),
            duration: 220.ms,
            curve: Curves.easeOutBack,
          );
    }

    return Semantics(
      button: true,
      selected: hasAmeened,
      label: hasAmeened ? l10n.dua_wall_ameen_done : l10n.dua_wall_say_ameen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: hasAmeened
            ? null
            : () {
                HapticFeedback.mediumImpact();
                tapped.value++;
                onTap();
              },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            badge,
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                hasAmeened ? l10n.dua_wall_ameen_done : l10n.dua_wall_say_ameen,
                key: ValueKey(hasAmeened),
                style: context.duaTypo.title.copyWith(color: UIColorsToken.textYellow),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(8)),
    );
    return Shimmer.fromColors(
      baseColor: UIColorsToken.bgSurface,
      highlightColor: UIColorsToken.bgTertiaryGreen,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            bar(140, 20),
            const SizedBox(height: 24),
            bar(300, 36),
            const SizedBox(height: 8),
            bar(260, 36),
            const SizedBox(height: 8),
            bar(200, 36),
            const SizedBox(height: 106),
            Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(color: UIColorsToken.bgSurface, shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }
}

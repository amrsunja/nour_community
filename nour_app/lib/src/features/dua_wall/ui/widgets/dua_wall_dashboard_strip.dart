import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/app_vibrations.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';

import '../../data/models/dua_wall_post_model.dart';
import '../state_management/dua_wall_preview_provider.dart';
import 'dua_wall_widgets.dart';

/// Dashboard Dua Wall section.
///
/// * Premium with duas on the wall: the first duas in an auto-playing
///   horizontal carousel, with a "See all" link.
/// * Free users, or an empty / unreachable wall: a compact animated teaser
///   card that presents the feature.
/// Every tap opens the wall (readable by everyone; posting is gated there).
/// Nothing is shown while a Premium user's first load is in flight.
class DuaWallDashboardStrip extends HookConsumerWidget {
  const DuaWallDashboardStrip({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPremium = ref.watch(isPremiumProvider);
    if (!isPremium) return _DuaWallTeaser(padding: padding, premiumEmpty: false);
    return _Strip(padding: padding);
  }
}

void _openWall(WidgetRef ref) {
  AppVibrations.buttonClick();
  ref.read(analyticsRepoProvider).trackFeatureOpen('dua_wall', source: 'dashboard');
  ref.read(navigationServicesProvider).toDuaWall();
}

class _Strip extends HookConsumerWidget {
  const _Strip({required this.padding});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(duaWallPreviewProvider);

    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(duaWallPreviewProvider.notifier).load());
      return null;
    }, const []);

    if (state.items.isEmpty) {
      // First load still running: wait (no teaser flash before the duas).
      if (!state.loaded) return const SizedBox.shrink();
      return _DuaWallTeaser(padding: padding, premiumEmpty: true);
    }

    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo.inter;

    void open() => _openWall(ref);

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l10n.dua_wall_title, style: typo.headline.copyWith(color: UIColorsToken.white)),
              ),
              UITap(
                onTap: open,
                child: Text(l10n.dashboard_see_all, style: typo.caption.copyWith(color: UIColorsToken.textYellow)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _AutoCarousel(items: state.items, onTap: open),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms).moveY(begin: 12, end: 0, curve: Curves.easeOutCubic);
  }
}

/// Compact animated card presenting the Dua Wall (same style as the quiz
/// picker cards): floating praying hands, twinkling stars, shimmer.
class _DuaWallTeaser extends ConsumerWidget {
  const _DuaWallTeaser({required this.padding, required this.premiumEmpty});

  final EdgeInsetsGeometry padding;

  /// Premium user, but no dua to show: invite them to share the first one.
  final bool premiumEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    return Padding(
      padding: padding,
      child: UIFeatureCard(
        title: l10n.dua_wall_title,
        subtitle: premiumEmpty ? l10n.dashboard_dua_wall_teaser_empty : l10n.dashboard_dua_wall_teaser,
        // Dashboard card black, like the other dashboard blocks.
        colors: const [UIColorsToken.black80, Color(0xff121212)],
        starry: true,
        compact: true,
        art: UIFloatingArt(
          child: UIGlowingBlock(
            shadow: UIShadowToken.texts,
            child: Assets.images.duaWallHands.image(height: 46, filterQuality: FilterQuality.high),
          ),
        ),
        onTap: () => _openWall(ref),
      ),
    ).animate().fadeIn(duration: 400.ms).moveY(begin: 16, end: 0, curve: Curves.easeOutCubic);
  }
}

/// Horizontal pager that advances by itself every few seconds (looping back
/// to the first card), and waits a little longer after the user swipes.
class _AutoCarousel extends HookWidget {
  const _AutoCarousel({required this.items, required this.onTap});

  final List<DuaWallPostModel> items;
  final VoidCallback onTap;

  static const _height = 116.0;
  static const _interval = Duration(seconds: 4);

  @override
  Widget build(BuildContext context) {
    final controller = usePageController(viewportFraction: 0.86);
    final timer = useRef<Timer?>(null);

    void schedule() {
      timer.value?.cancel();
      if (items.length < 2) return;
      timer.value = Timer.periodic(_interval, (_) {
        if (!controller.hasClients) return;
        final current = controller.page?.round() ?? 0;
        final next = current + 1 >= items.length ? 0 : current + 1;
        controller.animateToPage(
          next,
          duration: Duration(milliseconds: next == 0 ? 900 : 600),
          curve: Curves.easeInOutCubic,
        );
      });
    }

    useEffect(() {
      schedule();
      return () => timer.value?.cancel();
    }, [items.length]);

    return SizedBox(
      height: _height,
      child: NotificationListener<UserScrollNotification>(
        // The user took over: restart the countdown from now.
        onNotification: (_) {
          schedule();
          return false;
        },
        child: PageView.builder(
          controller: controller,
          padEnds: false,
          itemCount: items.length,
          itemBuilder: (context, i) => Padding(
            padding: EdgeInsetsDirectional.only(end: i == items.length - 1 ? 0 : 12),
            child: _DuaPreviewCard(dua: items[i], onTap: onTap),
          ),
        ),
      ),
    );
  }
}

/// Compact dua card: two lines of the dua, then avatar · name · time.
class _DuaPreviewCard extends StatelessWidget {
  const _DuaPreviewCard({required this.dua, required this.onTap});

  final DuaWallPostModel dua;
  final VoidCallback onTap;

  // Same gradient as the wall's own cards.
  static const _gradient = LinearGradient(
    begin: Alignment(-0.97, -0.25),
    end: Alignment(0.97, 0.25),
    colors: [Color(0xff404F3B), Color(0xff272E22)],
    stops: [0, 0.99],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocale.of(context);
    final typo = context.duaTypo;

    return UITap(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: _gradient,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: DuaWallColors.yellowBlur.withValues(alpha: 0.35)),
        ),
        child: Stack(
          children: [
            PositionedDirectional(
              end: -24,
              top: -30,
              child: IgnorePointer(
                child: UICornerGlow(diameter: 110, blur: 40, color: DuaWallColors.yellowBlur),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      dua.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: typo.bodyLarge.copyWith(height: 1.3),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DuaWallAuthorRow(
                    name: dua.authorName,
                    avatarUrl: dua.authorAvatarUrl,
                    isAnonymous: dua.isAnonymous,
                    time: DuaWallFormat.timeAgo(dua.createdAt, l10n),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

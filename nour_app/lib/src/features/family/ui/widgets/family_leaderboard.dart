import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models/family_leaderboard_entry_model.dart';
import '../state_management/family_leaderboard_provider.dart';
import 'family_decor.dart';
import 'family_seats_row.dart';

/// Top 5 by ajr (05 §8): Week / Month / All time, ranks 1–3 accented, "me"
/// highlighted, ties share a rank, no shaming copy for last place.
class FamilyLeaderboard extends HookConsumerWidget {
  const FamilyLeaderboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final state = ref.watch(familyLeaderboardProvider);
    final presenter = ref.read(familyLeaderboardProvider.notifier);

    useEffect(() {
      // Deferred: effects run during build, and load() writes provider state
      // synchronously before its first await. Writing then throws.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) presenter.load();
      });
      return null;
    }, const []);

    final entries = state.current;
    final allZero = entries != null && entries.every((e) => e.ajr == 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UITabs<FamilyLeaderboardPeriod>(
          items: [
            UITabItem(value: FamilyLeaderboardPeriod.week, label: l10n.family_period_week),
            UITabItem(value: FamilyLeaderboardPeriod.month, label: l10n.family_period_month),
            UITabItem(value: FamilyLeaderboardPeriod.all, label: l10n.family_period_all),
          ],
          selected: state.period,
          onChanged: presenter.setPeriod,
        ),
        const UISpace.vert(12),
        if (entries == null && state.isLoading)
          Shimmer.fromColors(
            baseColor: UIColorsToken.bgSurface,
            highlightColor: UIColorsToken.bgTertiaryGreen,
            child: Column(
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    height: 52,
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(12)),
                  ),
              ],
            ),
          )
        else if (entries == null && state.failed)
          Center(
            child: UIButton.textual(label: l10n.common_retry, onTap: () => presenter.load(force: true)),
          )
        else if (entries == null || entries.isEmpty || allZero)
          _Empty(period: state.period)
        else
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Column(
              key: ValueKey(state.period),
              children: [
                _Podium(entries: entries.take(3).toList()),
                const UISpace.vert(12),
                for (final e in entries.skip(3)) ...[_Row(entry: e), const UISpace.vert(8)],
              ],
            ),
          ),
        if (state.period == FamilyLeaderboardPeriod.all)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l10n.family_leaderboard_all_hint,
              textAlign: TextAlign.center,
              style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textParagraph),
            ),
          ),
      ],
    );
  }
}

const _rankColors = [Color(0xffE8C570), Color(0xffC9CED6), Color(0xffD08C5B)];

Color _rankColor(int rank) => rank >= 1 && rank <= 3 ? _rankColors[rank - 1] : UIColorsToken.textParagraph;

/// Top 3 on pedestals: 2nd, 1st, 3rd. Position follows list order, the
/// number shown is the server rank (ties share a rank).
class _Podium extends ConsumerWidget {
  const _Podium({required this.entries});
  final List<FamilyLeaderboardEntryModel> entries;

  static const _heights = [96.0, 70.0, 54.0];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = [if (entries.length > 1) 1, 0, if (entries.length > 2) 2];
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
      decoration: familyCardDecoration(radius: 20),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final i in order)
            Expanded(
              child: _PodiumStep(
                entry: entries[i],
                height: _heights[i],
                first: i == 0,
                delay: reduceMotion ? Duration.zero : Duration(milliseconds: 120 + 140 * (2 - i)),
                animate: !reduceMotion,
              ),
            ),
        ],
      ),
    );
  }
}

class _PodiumStep extends ConsumerWidget {
  const _PodiumStep({required this.entry, required this.height, required this.first, required this.delay, required this.animate});
  final FamilyLeaderboardEntryModel entry;
  final double height;
  final bool first;
  final Duration delay;
  final bool animate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final color = _rankColor(entry.rank);
    final name = entry.isMe ? l10n.family_you : (entry.name ?? l10n.family_member_fallback);
    final avatarSize = first ? 60.0 : 48.0;

    Widget crown = Assets.images.premiumCrown.image(width: 30, filterQuality: FilterQuality.medium);
    if (animate) {
      crown = crown
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .moveY(begin: -2, end: 2, duration: 1600.ms, curve: Curves.easeInOut)
          .rotate(begin: -0.04, end: 0.04, duration: 1600.ms, curve: Curves.easeInOut);
    }

    final top = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (first) ...[crown, const UISpace.vert(2)],
        FamilyAvatar(seed: entry.userId, name: entry.name, avatarUrl: entry.avatarUrl, size: avatarSize, ring: color),
        const UISpace.vert(8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: typo.inter.headline.copyWith(color: entry.isMe ? UIColorsToken.textYellow : UIColorsToken.white),
          ),
        ),
        const UISpace.vert(2),
        Text(l10n.family_ajr_points(entry.ajr), style: typo.inter.caption.copyWith(color: UIColorsToken.textYellow)),
        const UISpace.vert(10),
      ],
    );

    Widget pedestal = Container(
      height: height,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.38), color.withValues(alpha: 0.04)],
        ),
        border: Border(top: BorderSide(color: color.withValues(alpha: 0.8), width: 1.5)),
      ),
      alignment: Alignment.topCenter,
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        '${entry.rank}',
        style: typo.inter.largeTitle.copyWith(color: color, fontWeight: FontWeight.w800),
      ),
    );

    if (animate) {
      pedestal = pedestal.animate(delay: delay).scaleY(begin: 0, end: 1, alignment: Alignment.bottomCenter, duration: 600.ms, curve: Curves.easeOutBack);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          top.animate(delay: delay + 250.ms).fadeIn(duration: 350.ms).moveY(begin: 16, end: 0, duration: 500.ms, curve: Curves.easeOutBack),
          pedestal,
        ],
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [top, pedestal]);
  }
}

class _Row extends ConsumerWidget {
  const _Row({required this.entry});
  final FamilyLeaderboardEntryModel entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final rankColor = _rankColor(entry.rank);
    final name = entry.isMe ? l10n.family_you : (entry.name ?? l10n.family_member_fallback);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: familyCardDecoration(highlight: entry.isMe, radius: 14),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${entry.rank}',
              style: typo.inter.title.copyWith(color: rankColor, fontWeight: FontWeight.w700),
            ),
          ),
          FamilyAvatar(seed: entry.userId, name: entry.name, avatarUrl: entry.avatarUrl, size: 36),
          const UISpace.horz(10),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: typo.inter.headline.copyWith(color: UIColorsToken.white),
            ),
          ),
          Text(l10n.family_ajr_points(entry.ajr), style: typo.inter.headline.copyWith(color: UIColorsToken.textYellow)),
        ],
      ),
    );
  }
}

class _Empty extends ConsumerWidget {
  const _Empty({required this.period});
  final FamilyLeaderboardPeriod period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return Container(
      decoration: familyCardDecoration(radius: 20),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(child: FamilyFloatingStars(dense: false)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Column(
              children: [
                Assets.images.premiumCrown.image(height: 44, filterQuality: FilterQuality.medium),
                const UISpace.vert(12),
                Text(
                  l10n.family_leaderboard_empty,
                  textAlign: TextAlign.center,
                  style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.white.withValues(alpha: 0.8)),
                ),
                const UISpace.vert(14),
                UIButton.secondary(label: l10n.dashboard_start_dhikr, isSmall: true, onTap: () => ref.read(navigationServicesProvider).toDhikrsList()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

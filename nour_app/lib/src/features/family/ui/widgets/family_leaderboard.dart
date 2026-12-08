import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:shimmer/shimmer.dart';

import '../../data/models/family_leaderboard_entry_model.dart';
import '../state_management/family_leaderboard_provider.dart';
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
          Center(child: UIButton.textual(label: l10n.common_retry, onTap: () => presenter.load(force: true)))
        else if (entries == null || entries.isEmpty || allZero)
          _Empty(period: state.period)
        else
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Column(
              key: ValueKey(state.period),
              children: [
                for (final e in entries) ...[
                  _Row(entry: e),
                  const UISpace.vert(8),
                ],
              ],
            ),
          ),
        if (state.period == FamilyLeaderboardPeriod.all)
          Text(
            l10n.family_leaderboard_all_hint,
            textAlign: TextAlign.center,
            style: typo.inter.smallCaption.copyWith(color: UIColorsToken.textParagraph),
          ),
      ],
    );
  }
}

class _Row extends ConsumerWidget {
  const _Row({required this.entry});
  final FamilyLeaderboardEntryModel entry;

  static const _rankColors = [Color(0xffE8C570), Color(0xffC9CED6), Color(0xffD08C5B)];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final rankColor = entry.rank >= 1 && entry.rank <= 3 ? _rankColors[entry.rank - 1] : UIColorsToken.textParagraph;
    final name = entry.isMe ? l10n.family_you : (entry.name ?? l10n.family_member_fallback);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: entry.isMe ? const Color(0xff252219) : UIColorsToken.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: entry.isMe ? UIColorsToken.textYellow.withValues(alpha: 0.5) : Colors.transparent),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text('${entry.rank}', style: typo.inter.title.copyWith(color: rankColor, fontWeight: FontWeight.w700)),
          ),
          FamilyAvatar(seed: entry.userId, name: entry.name, avatarUrl: entry.avatarUrl, size: 34),
          const UISpace.horz(10),
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: typo.inter.headline.copyWith(color: UIColorsToken.white)),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: UIColorsToken.bgSurface, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Text(
            l10n.family_leaderboard_empty,
            textAlign: TextAlign.center,
            style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph),
          ),
          const UISpace.vert(10),
          UIButton.secondary(
            label: l10n.dashboard_start_dhikr,
            isSmall: true,
            onTap: () => ref.read(navigationServicesProvider).toDhikrsList(),
          ),
        ],
      ),
    );
  }
}

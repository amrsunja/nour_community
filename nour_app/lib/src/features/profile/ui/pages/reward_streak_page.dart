import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/audio/app_sound.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';

import '../../domain/streak_week.dart';
import '../state_management/reward_provider.dart';
import '../widgets/reward_scaffold.dart';
import '../widgets/reward_streak_flame.dart';
import '../widgets/reward_week_row.dart';

/// Reward shown each time the user banks a new streak day. Pushed by the
/// realtime reward coordinator; displays "Day N" with the week progress.
@RoutePage()
class RewardStreakPage extends ConsumerWidget {
  const RewardStreakPage({
    super.key,
    @QueryParam('streakDay') this.streakDay = 1,
  });

  final int streakDay;

  /// Mon→Sun states, same as the dashboard's with today just banked. A
  /// completed 7-day streak fills the whole week.
  List<UIStreakDayState> _weekStates(List<DateTime> completedDays) {
    if (streakDay >= 7) {
      return List.filled(7, UIStreakDayState.validated);
    }
    final now = DateTime.now();
    return streakWeek(now, days: streakDay, lastCounted: now, completedDays: completedDays);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final nav = ref.read(navigationServicesProvider);
    final completedDays =
        ref.watch(rewardProvider.select((s) => s.completedDays)) ?? const [];

    return RewardScaffold(
      // A completed 7-day streak is a significant milestone (achievement_2);
      // ordinary streak days are a basic achievement (achievement_1).
      celebrationSound:
          streakDay >= 7 ? AppSound.achievement2 : AppSound.achievement1,
      badge: RewardStreakFlame(streakDay: streakDay),
      title: l10n.reward_streak_day_title(streakDay),
      subtitle: l10n.reward_streak_congrats(streakDay),
      content: RewardWeekRow(states: _weekStates(completedDays)),
      primaryLabel: l10n.reward_alhamdulilah,
      secondaryLabel: l10n.reward_go_further,
      onPrimary: context.pop,
      onSecondary: () {
        context.pop();
        nav.toDhikrsList();
      },
    );
  }
}

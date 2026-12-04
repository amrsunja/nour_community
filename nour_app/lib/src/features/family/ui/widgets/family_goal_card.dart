import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../data/models/family_goal_model.dart';
import '../state_management/family_goals_provider.dart';

String goalLabel(AppLocale l, FamilyGoalKind kind) => switch (kind) {
      FamilyGoalKind.dhikr => l.family_goal_dhikr,
      FamilyGoalKind.quiz => l.family_goal_quiz,
      FamilyGoalKind.dailyDua => l.family_goal_daily_dua,
      FamilyGoalKind.quran => l.family_goal_quran,
      FamilyGoalKind.ramadan => l.family_goal_ramadan,
    };

String goalDescription(AppLocale l, FamilyGoalKind kind) => switch (kind) {
      FamilyGoalKind.dhikr => l.family_goal_dhikr_desc,
      FamilyGoalKind.quiz => l.family_goal_quiz_desc,
      FamilyGoalKind.dailyDua => l.family_goal_daily_dua_desc,
      FamilyGoalKind.quran => l.family_goal_quran_desc,
      FamilyGoalKind.ramadan => l.family_goal_ramadan_desc,
    };

/// A family goal: progress bar, milestones, top contributors, days left.
class FamilyGoalCard extends ConsumerWidget {
  const FamilyGoalCard({super.key, required this.goal, this.canCancel = false});

  final FamilyGoalModel goal;
  final bool canCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final completed = goal.status == FamilyGoalStatus.completed;
    final daysLeft = goal.remaining.inDays;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: UIColorsToken.bgPriGreen,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: completed ? UIColorsToken.textYellow : UIColorsToken.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(goalLabel(l10n, goal.kind), style: typo.inter.title.copyWith(color: UIColorsToken.white))),
              Text('${goal.percent}%', style: typo.inter.title.copyWith(color: UIColorsToken.textYellow)),
              if (canCancel && goal.isActive)
                UITap(
                  onTap: () => _confirmCancel(context, ref),
                  child: SizedBox(width: 36, height: 32, child: Icon(Icons.close, size: 18, color: UIColorsToken.textParagraph)),
                ),
            ],
          ),
          const UISpace.vert(10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: goal.ratio),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                backgroundColor: UIColorsToken.white.withValues(alpha: 0.1),
                valueColor: const AlwaysStoppedAnimation(UIColorsToken.yellow),
              ),
            ),
          ),
          const UISpace.vert(8),
          Row(
            children: [
              Text(
                l10n.family_goal_progress(goal.progress, goal.target),
                style: typo.inter.caption.copyWith(color: UIColorsToken.textParagraph),
              ),
              const Spacer(),
              Text(
                completed
                    ? l10n.family_goal_completed
                    : daysLeft >= 1
                        ? l10n.family_goal_days_left(daysLeft)
                        : l10n.family_goal_last_day,
                style: typo.inter.caption.copyWith(color: completed ? UIColorsToken.textYellow : UIColorsToken.textParagraph),
              ),
            ],
          ),
          if (goal.contributions.isNotEmpty) ...[
            const UISpace.vert(10),
            Text(
              goal.contributions
                  .take(3)
                  .map((c) => '${c.name ?? l10n.family_former_member} · ${c.amount}')
                  .join('   '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: typo.inter.smallCaption.copyWith(color: UIColorsToken.white.withValues(alpha: 0.6)),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final l10n = ref.read(l10nProvider);
    final ok = await UIBottomSheet.show<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.family_goal_cancel_confirm,
                textAlign: TextAlign.center,
                style: UITheme.of(ctx).typo.inter.title.copyWith(color: UIColorsToken.white),
              ),
              const UISpace.vert(20),
              UIButton.primary(label: l10n.family_goal_cancel, fullWidth: true, onTap: () => Navigator.of(ctx).pop(true)),
              UIButton.textual(label: l10n.common_cancel, fullWidth: true, onTap: () => Navigator.of(ctx).pop(false)),
            ],
          ),
        ),
      ),
    );
    if (ok == true) await ref.read(familyGoalsActionsProvider).cancel(goal.id);
  }
}

/// Owner: pick a predefined goal (05 §9.3).
abstract final class FamilyGoalCreateSheet {
  static Future<void> show(BuildContext context, {required int members, required Set<FamilyGoalKind> active}) {
    return UIBottomSheet.show<void>(
      context: context,
      builder: (_) => _GoalCreateBody(members: members, active: active),
    );
  }
}

class _GoalCreateBody extends ConsumerWidget {
  const _GoalCreateBody({required this.members, required this.active});
  final int members;
  final Set<FamilyGoalKind> active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final templates = ref.watch(familyGoalTemplatesProvider);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.family_goal_create_title, textAlign: TextAlign.center, style: typo.inter.titleMedium.copyWith(color: UIColorsToken.white)),
            const UISpace.vert(16),
            templates.when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: UIColorsToken.textYellow))),
              error: (_, _) => Text(l10n.error_api_family_load_failed, style: typo.inter.bodyMedium.copyWith(color: UIColorsToken.textParagraph)),
              data: (list) => Column(
                children: [
                  for (final t in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Opacity(
                        opacity: active.contains(t.kind) ? 0.45 : 1,
                        child: UIGradientCard(
                          padding: const EdgeInsets.all(14),
                          onTap: active.contains(t.kind)
                              ? null
                              : () async {
                                  final ok = await ref.read(familyGoalsActionsProvider).create(t.kind);
                                  if (ok && context.mounted) Navigator.of(context).pop();
                                },
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(goalLabel(l10n, t.kind), style: typo.inter.title.copyWith(color: UIColorsToken.white)),
                                    const UISpace.vert(4),
                                    Text(goalDescription(l10n, t.kind), style: typo.inter.bodySmall.copyWith(color: UIColorsToken.textParagraph)),
                                    const UISpace.vert(4),
                                    Text(
                                      t.durationDays == null
                                          ? l10n.family_goal_target_ramadan(t.targetPerMember * members)
                                          : l10n.family_goal_target(t.targetPerMember * members, t.durationDays!),
                                      style: typo.inter.caption.copyWith(color: UIColorsToken.textYellow),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.add_circle_outline, color: UIColorsToken.textYellow),
                            ],
                          ),
                        ),
                      ),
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

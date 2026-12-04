import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../data/family_repo.dart';
import '../../data/models/family_goal_model.dart';
import 'family_provider.dart';

/// Goal templates (admin-editable catalog, readable by clients).
final familyGoalTemplatesProvider = FutureProvider.autoDispose<List<FamilyGoalTemplateModel>>((ref) async {
  final res = await ref.read(familyRepoProvider).goalTemplates();
  return res.when((list) => list, (_) => const []);
});

final familyGoalsActionsProvider = Provider((ref) => FamilyGoalsActions(ref));

/// Owner actions on goals. Progress itself is computed by database triggers
/// from real activity — the app never reports progress (05 §9.4).
class FamilyGoalsActions {
  FamilyGoalsActions(this.ref);
  final Ref ref;

  Future<bool> create(FamilyGoalKind kind) async {
    final res = await ref.read(familyRepoProvider).createGoal(kind);
    return res.when((_) {
      ref.read(analyticsRepoProvider).trackFamily(AnalyticsEvents.familyGoalCreated, {'kind': kind.value});
      ref.read(familyProvider.notifier).load(silent: true);
      return true;
    }, (f) {
      ref.read(appEventProvider).send(ShowErrorEvent(f));
      return false;
    });
  }

  Future<bool> cancel(String goalId) async {
    final res = await ref.read(familyRepoProvider).cancelGoal(goalId);
    return res.when((_) {
      ref.read(familyProvider.notifier).load(silent: true);
      return true;
    }, (f) {
      ref.read(appEventProvider).send(ShowErrorEvent(f));
      return false;
    });
  }
}

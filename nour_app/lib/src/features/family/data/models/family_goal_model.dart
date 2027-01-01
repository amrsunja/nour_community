import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// Predefined goal kinds (05 §9.1). Values match `family_goal_templates.kind`.
enum FamilyGoalKind {
  dhikr('family_dhikr'),
  quiz('family_quiz'),
  dailyDua('family_daily_dua'),
  quran('family_quran'),
  ramadan('family_ramadan');

  const FamilyGoalKind(this.value);
  final String value;

  static FamilyGoalKind? fromValue(String? v) {
    for (final k in values) {
      if (k.value == v) return k;
    }
    return null;
  }
}

enum FamilyGoalStatus {
  active,
  completed,
  expired,
  cancelled;

  static FamilyGoalStatus fromString(String? v) =>
      FamilyGoalStatus.values.firstWhere((s) => s.name == v, orElse: () => FamilyGoalStatus.active);
}

class FamilyGoalContributionModel extends Equatable {
  const FamilyGoalContributionModel({this.userId, this.name, required this.amount});

  /// Null for former members (their contribution stays, their identity doesn't).
  final String? userId;
  final String? name;
  final int amount;

  factory FamilyGoalContributionModel.fromJson(Json json) => FamilyGoalContributionModel(
        userId: json['user_id'] as String?,
        name: json['name'] as String?,
        amount: (json['amount'] as num?)?.toInt() ?? 0,
      );

  @override
  List<Object?> get props => [userId, name, amount];
}

class FamilyGoalModel extends Equatable {
  const FamilyGoalModel({
    required this.id,
    required this.kind,
    required this.target,
    required this.progress,
    required this.status,
    required this.endsAt,
    this.startsAt,
    this.completedAt,
    this.milestones = const [],
    this.contributions = const [],
  });

  final String id;
  final FamilyGoalKind kind;
  final int target;
  final int progress;
  final FamilyGoalStatus status;
  final DateTime? startsAt;
  final DateTime endsAt;
  final DateTime? completedAt;
  final List<int> milestones;
  final List<FamilyGoalContributionModel> contributions;

  double get ratio => target <= 0 ? 0 : (progress / target).clamp(0, 1).toDouble();
  int get percent => (ratio * 100).floor();
  bool get isActive => status == FamilyGoalStatus.active;
  Duration get remaining => endsAt.difference(DateTime.now().toUtc());

  static FamilyGoalModel? tryParse(Json json) {
    final kind = FamilyGoalKind.fromValue(json['kind'] as String?);
    final ends = DateTime.tryParse(json['ends_at'] as String? ?? '');
    if (kind == null || ends == null) return null;
    return FamilyGoalModel(
      id: json['id'] as String,
      kind: kind,
      target: (json['target'] as num?)?.toInt() ?? 1,
      progress: (json['progress'] as num?)?.toInt() ?? 0,
      status: FamilyGoalStatus.fromString(json['status'] as String?),
      startsAt: DateTime.tryParse(json['starts_at'] as String? ?? '')?.toUtc(),
      endsAt: ends.toUtc(),
      completedAt: DateTime.tryParse(json['completed_at'] as String? ?? '')?.toUtc(),
      milestones: [for (final m in (json['milestones'] as List? ?? const [])) (m as num).toInt()],
      contributions: [
        for (final c in (json['contributions'] as List? ?? const []))
          FamilyGoalContributionModel.fromJson((c as Map).cast<String, dynamic>()),
      ],
    );
  }

  static List<FamilyGoalModel> listFromJson(Object? raw) => [
        for (final g in (raw as List? ?? const [])) ?tryParse((g as Map).cast<String, dynamic>()),
      ];

  @override
  List<Object?> get props => [id, kind, target, progress, status, startsAt, endsAt, completedAt, milestones, contributions];
}

/// Admin-editable catalog row (`family_goal_templates`, readable by clients).
class FamilyGoalTemplateModel extends Equatable {
  const FamilyGoalTemplateModel({
    required this.kind,
    required this.targetPerMember,
    this.durationDays,
    this.sortOrder = 0,
  });

  final FamilyGoalKind kind;
  final int targetPerMember;

  /// Null = Ramadan window.
  final int? durationDays;
  final int sortOrder;

  static FamilyGoalTemplateModel? tryParse(Json json) {
    final kind = FamilyGoalKind.fromValue(json['kind'] as String?);
    if (kind == null) return null;
    return FamilyGoalTemplateModel(
      kind: kind,
      targetPerMember: (json['target_per_member'] as num?)?.toInt() ?? 1,
      durationDays: (json['duration_days'] as num?)?.toInt(),
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [kind, targetPerMember, durationDays, sortOrder];
}

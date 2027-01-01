import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import 'family_goal_model.dart';
import 'family_invite_model.dart';
import 'family_member_model.dart';

class FamilyGroupModel extends Equatable {
  const FamilyGroupModel({
    required this.id,
    required this.ownerId,
    this.name,
    this.ownerName,
    this.isActive = false,
    this.seatsTotal = 5,
    this.seatsUsed = 1,
    this.expiresAt,
    this.willRenew,
    this.billingIssue = false,
  });

  final String id;
  final String ownerId;
  final String? name;
  final String? ownerName;
  final bool isActive;
  final int seatsTotal;
  final int seatsUsed;

  /// Owner only (null for members).
  final DateTime? expiresAt;
  final bool? willRenew;
  final bool billingIssue;

  int get seatsLeft => (seatsTotal - seatsUsed).clamp(0, seatsTotal);

  factory FamilyGroupModel.fromJson(Json json) => FamilyGroupModel(
        id: json['id'] as String,
        ownerId: json['owner_id'] as String,
        name: json['name'] as String?,
        ownerName: json['owner_name'] as String?,
        isActive: json['is_active'] == true,
        seatsTotal: (json['seats_total'] as num?)?.toInt() ?? 5,
        seatsUsed: (json['seats_used'] as num?)?.toInt() ?? 1,
        expiresAt: DateTime.tryParse(json['expires_at'] as String? ?? '')?.toUtc(),
        willRenew: json['will_renew'] as bool?,
        billingIssue: json['billing_issue'] == true,
      );

  @override
  List<Object?> get props => [id, ownerId, name, ownerName, isActive, seatsTotal, seatsUsed, expiresAt, willRenew, billingIssue];
}

/// `fn_family_overview()` payload (05 §7). `group == null` → not in a family.
class FamilyOverviewModel extends Equatable {
  const FamilyOverviewModel({
    this.group,
    this.myRole,
    this.members = const [],
    this.pendingInvites = const [],
    this.activeGoals = const [],
  });

  static const none = FamilyOverviewModel();

  final FamilyGroupModel? group;
  final FamilyRole? myRole;
  final List<FamilyMemberModel> members;
  final List<FamilyInviteModel> pendingInvites;
  final List<FamilyGoalModel> activeGoals;

  bool get inFamily => group != null;
  bool get isOwner => myRole == FamilyRole.owner;
  bool get isFull => (group?.seatsUsed ?? 0) >= (group?.seatsTotal ?? 5);

  /// Seats that are neither taken nor reserved by a pending invite.
  int get freeSeats {
    final g = group;
    if (g == null) return 0;
    return (g.seatsTotal - g.seatsUsed - pendingInvites.where((i) => !i.isExpired).length).clamp(0, g.seatsTotal);
  }

  FamilyInviteModel? get latestInvite {
    final valid = pendingInvites.where((i) => !i.isExpired).toList()
      ..sort((a, b) => b.expiresAt.compareTo(a.expiresAt));
    return valid.isEmpty ? null : valid.first;
  }

  factory FamilyOverviewModel.fromJson(Json json) {
    final group = json['group'];
    if (group is! Map) return none;
    final me = (json['me'] as Map?)?.cast<String, dynamic>();
    return FamilyOverviewModel(
      group: FamilyGroupModel.fromJson(group.cast<String, dynamic>()),
      myRole: FamilyRole.fromString(me?['role'] as String?),
      members: [
        for (final m in (json['members'] as List? ?? const []))
          FamilyMemberModel.fromJson((m as Map).cast<String, dynamic>()),
      ],
      pendingInvites: [
        for (final i in (json['pending_invites'] as List? ?? const []))
          FamilyInviteModel.fromJson((i as Map).cast<String, dynamic>()),
      ],
      activeGoals: FamilyGoalModel.listFromJson(json['active_goals']),
    );
  }

  @override
  List<Object?> get props => [group, myRole, members, pendingInvites, activeGoals];
}

import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// A pending invitation (owner only). The code IS the invitation (D5).
class FamilyInviteModel extends Equatable {
  const FamilyInviteModel({required this.id, required this.code, required this.expiresAt});

  final String id;
  final String code;
  final DateTime expiresAt;

  Duration get remaining => expiresAt.difference(DateTime.now().toUtc());
  bool get isExpired => remaining.isNegative;

  factory FamilyInviteModel.fromJson(Json json) => FamilyInviteModel(
        id: (json['id'] ?? json['invite_id']) as String,
        code: json['code'] as String,
        expiresAt: DateTime.parse(json['expires_at'] as String).toUtc(),
      );

  @override
  List<Object?> get props => [id, code, expiresAt];
}

/// What the invitee sees before joining: names + avatar only (R5.1).
enum FamilyInviteMyStatus {
  none,
  memberOfThis,
  ownerOfThis,
  inOtherFamily;

  static FamilyInviteMyStatus fromString(String? v) => switch (v) {
        'member_of_this' => FamilyInviteMyStatus.memberOfThis,
        'owner_of_this' => FamilyInviteMyStatus.ownerOfThis,
        'in_other_family' => FamilyInviteMyStatus.inOtherFamily,
        _ => FamilyInviteMyStatus.none,
      };
}

class FamilyInvitePreviewModel extends Equatable {
  const FamilyInvitePreviewModel({
    required this.code,
    this.ownerName,
    this.ownerAvatarUrl,
    this.groupName,
    this.memberCount = 1,
    this.seatsLeft = 4,
    this.expiresAt,
    this.myStatus = FamilyInviteMyStatus.none,
  });

  final String code;
  final String? ownerName;
  final String? ownerAvatarUrl;
  final String? groupName;
  final int memberCount;
  final int seatsLeft;
  final DateTime? expiresAt;
  final FamilyInviteMyStatus myStatus;

  factory FamilyInvitePreviewModel.fromJson(Json json) => FamilyInvitePreviewModel(
        code: json['code'] as String,
        ownerName: json['owner_name'] as String?,
        ownerAvatarUrl: json['owner_avatar_url'] as String?,
        groupName: json['group_name'] as String?,
        memberCount: (json['member_count'] as num?)?.toInt() ?? 1,
        seatsLeft: (json['seats_left'] as num?)?.toInt() ?? 0,
        expiresAt: DateTime.tryParse(json['expires_at'] as String? ?? '')?.toUtc(),
        myStatus: FamilyInviteMyStatus.fromString(json['my_status'] as String?),
      );

  @override
  List<Object?> get props => [code, ownerName, ownerAvatarUrl, groupName, memberCount, seatsLeft, expiresAt, myStatus];
}

import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// Leaderboard filter. Week = ISO Monday in the viewer's local time (O2);
/// all = since the member joined this family (O5).
enum FamilyLeaderboardPeriod {
  week,
  month,
  all;
}

class FamilyLeaderboardEntryModel extends Equatable {
  const FamilyLeaderboardEntryModel({
    required this.rank,
    required this.userId,
    required this.ajr,
    this.name,
    this.avatarUrl,
    this.isMe = false,
  });

  /// Ties share a rank.
  final int rank;
  final String userId;
  final String? name;
  final String? avatarUrl;
  final int ajr;
  final bool isMe;

  factory FamilyLeaderboardEntryModel.fromJson(Json json) => FamilyLeaderboardEntryModel(
        rank: (json['rank'] as num?)?.toInt() ?? 0,
        userId: json['user_id'] as String,
        name: json['name'] as String?,
        avatarUrl: json['avatar_url'] as String?,
        ajr: (json['ajr'] as num?)?.toInt() ?? 0,
        isMe: json['is_me'] == true,
      );

  @override
  List<Object?> get props => [rank, userId, name, avatarUrl, ajr, isMe];
}

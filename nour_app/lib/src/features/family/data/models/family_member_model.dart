import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

enum FamilyRole {
  owner,
  member;

  static FamilyRole fromString(String? v) => v == 'owner' ? FamilyRole.owner : FamilyRole.member;
}

/// Today's activity chips of a member (their OWN local day).
class FamilyTodayModel extends Equatable {
  const FamilyTodayModel({
    this.dhikrDone = false,
    this.quickActionDone = false,
    this.streakCounted = false,
  });

  final bool dhikrDone;
  final bool quickActionDone;
  final bool streakCounted;

  factory FamilyTodayModel.fromJson(Json? json) => FamilyTodayModel(
        dhikrDone: json?['dhikr_done'] == true,
        quickActionDone: json?['quick_action_done'] == true,
        streakCounted: json?['streak_counted'] == true,
      );

  @override
  List<Object?> get props => [dhikrDone, quickActionDone, streakCounted];
}

/// Whitelisted member data (R5.1): id, display name, avatar, streak, ajr
/// aggregates, today's booleans, role, joined date. Nothing else.
class FamilyMemberModel extends Equatable {
  const FamilyMemberModel({
    required this.userId,
    required this.role,
    this.name,
    this.avatarUrl,
    this.joinedAt,
    this.isMe = false,
    this.currentStreak = 0,
    this.ajrToday = 0,
    this.ajrWeek = 0,
    this.today = const FamilyTodayModel(),
  });

  final String userId;
  final FamilyRole role;
  final String? name;
  final String? avatarUrl;
  final DateTime? joinedAt;
  final bool isMe;
  final int currentStreak;
  final int ajrToday;
  final int ajrWeek;
  final FamilyTodayModel today;

  bool get isOwner => role == FamilyRole.owner;

  /// Up to two initials for avatar placeholders ("Karim Rahmani" → "KR").
  String get initials {
    final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters2(2).toUpperCase();
    return (parts[0].characters2(1) + parts[1].characters2(1)).toUpperCase();
  }

  static int _int(Object? v) => (v as num?)?.toInt() ?? 0;

  factory FamilyMemberModel.fromJson(Json json) => FamilyMemberModel(
        userId: json['user_id'] as String,
        role: FamilyRole.fromString(json['role'] as String?),
        name: json['name'] as String?,
        avatarUrl: json['avatar_url'] as String?,
        joinedAt: DateTime.tryParse(json['joined_at'] as String? ?? ''),
        isMe: json['is_me'] == true,
        currentStreak: _int(json['current_streak']),
        ajrToday: _int(json['ajr_today']),
        ajrWeek: _int(json['ajr_week']),
        today: FamilyTodayModel.fromJson((json['today'] as Map?)?.cast<String, dynamic>()),
      );

  @override
  List<Object?> get props => [userId, role, name, avatarUrl, joinedAt, isMe, currentStreak, ajrToday, ajrWeek, today];
}

extension on String {
  String characters2(int n) => runes.take(n).map(String.fromCharCode).join();
}

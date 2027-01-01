import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// `published` = on the wall. `underReview` = reported twice, off the wall
/// until an admin decides ("In review" badge).
enum DuaWallStatus {
  published,
  underReview;

  static DuaWallStatus fromString(String? v) => v == 'under_review' ? underReview : published;
}

/// One of the current user's duas ("My duas", fn_dua_wall_my_duas).
class DuaWallMyDuaModel extends Equatable {
  const DuaWallMyDuaModel({
    required this.id,
    required this.body,
    required this.createdAt,
    this.language = 'en',
    this.isAnonymous = false,
    this.status = DuaWallStatus.published,
    this.ameenCount = 0,
    this.editedAt,
  });

  final String id;
  final String body;
  final String language;
  final bool isAnonymous;
  final DuaWallStatus status;
  final int ameenCount;
  final DateTime createdAt;
  final DateTime? editedAt;

  bool get isUnderReview => status == DuaWallStatus.underReview;

  factory DuaWallMyDuaModel.fromJson(Json json) => DuaWallMyDuaModel(
    id: json['id'] as String,
    body: (json['body'] as String?) ?? '',
    language: (json['language'] as String?) ?? 'en',
    isAnonymous: json['is_anonymous'] == true,
    status: DuaWallStatus.fromString(json['status'] as String?),
    ameenCount: (json['ameen_count'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
    editedAt: DateTime.tryParse(json['edited_at'] as String? ?? '')?.toLocal(),
  );

  @override
  List<Object?> get props => [id, body, language, isAnonymous, status, ameenCount, createdAt, editedAt];
}

/// Can the current user post today? (fn_dua_wall_my_status)
class DuaWallMyStatusModel extends Equatable {
  const DuaWallMyStatusModel({this.isPremium = false, this.postedToday = false});

  final bool isPremium;
  final bool postedToday;

  factory DuaWallMyStatusModel.fromJson(Json? json) =>
      DuaWallMyStatusModel(isPremium: json?['is_premium'] == true, postedToday: json?['posted_today'] == true);

  @override
  List<Object?> get props => [isPremium, postedToday];
}

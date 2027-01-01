import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// One dua on the wall (fn_dua_wall_feed). Author columns are null when the
/// dua is anonymous: the server never sends who wrote it.
class DuaWallPostModel extends Equatable {
  const DuaWallPostModel({
    required this.id,
    required this.body,
    required this.createdAt,
    this.language = 'en',
    this.isAnonymous = false,
    this.authorName,
    this.authorAvatarUrl,
    this.ameenCount = 0,
    this.hasAmeened = false,
    this.seen = false,
  });

  final String id;
  final String body;
  final String language;
  final bool isAnonymous;
  final String? authorName;
  final String? authorAvatarUrl;
  final int ameenCount;
  final bool hasAmeened;
  final DateTime createdAt;

  /// `true` = from the "already seen before this session" segment.
  final bool seen;

  factory DuaWallPostModel.fromJson(Json json) => DuaWallPostModel(
    id: json['id'] as String,
    body: (json['body'] as String?) ?? '',
    language: (json['language'] as String?) ?? 'en',
    isAnonymous: json['is_anonymous'] == true,
    authorName: json['author_name'] as String?,
    authorAvatarUrl: json['author_avatar_url'] as String?,
    ameenCount: (json['ameen_count'] as num?)?.toInt() ?? 0,
    hasAmeened: json['has_ameened'] == true,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
    seen: json['seen'] == true,
  );

  DuaWallPostModel copyWith({int? ameenCount, bool? hasAmeened}) => DuaWallPostModel(
    id: id,
    body: body,
    language: language,
    isAnonymous: isAnonymous,
    authorName: authorName,
    authorAvatarUrl: authorAvatarUrl,
    ameenCount: ameenCount ?? this.ameenCount,
    hasAmeened: hasAmeened ?? this.hasAmeened,
    createdAt: createdAt,
    seen: seen,
  );

  DuaWallFeedCursor get cursor => DuaWallFeedCursor(seen: seen, createdAt: createdAt, id: id);

  @override
  List<Object?> get props => [
    id,
    body,
    language,
    isAnonymous,
    authorName,
    authorAvatarUrl,
    ameenCount,
    hasAmeened,
    createdAt,
    seen,
  ];
}

/// Keyset cursor of the feed: the last row received.
class DuaWallFeedCursor extends Equatable {
  const DuaWallFeedCursor({required this.seen, required this.createdAt, required this.id});

  final bool seen;
  final DateTime createdAt;
  final String id;

  @override
  List<Object?> get props => [seen, createdAt, id];
}

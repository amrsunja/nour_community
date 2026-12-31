import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import '../../domain/dua_wall_report_reason.dart';

class DuaWallAdminReportModel extends Equatable {
  const DuaWallAdminReportModel({required this.reason, required this.createdAt, this.details, this.resolved = false});

  final DuaWallReportReason reason;
  final String? details;
  final bool resolved;
  final DateTime createdAt;

  factory DuaWallAdminReportModel.fromJson(Json json) => DuaWallAdminReportModel(
    reason: DuaWallReportReason.fromValue(json['reason'] as String?),
    details: json['details'] as String?,
    resolved: json['resolved'] == true,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
  );

  @override
  List<Object?> get props => [reason, details, resolved, createdAt];
}

/// A reported dua in the admin panel (fn_admin_dua_wall_reports).
class DuaWallAdminItemModel extends Equatable {
  const DuaWallAdminItemModel({
    required this.id,
    required this.body,
    required this.status,
    required this.authorId,
    required this.createdAt,
    this.language = 'en',
    this.isAnonymous = false,
    this.authorName,
    this.ameenCount = 0,
    this.reportCount = 0,
    this.reports = const [],
  });

  final String id;
  final String body;
  final String language;
  final bool isAnonymous;
  final String status;
  final String authorId;
  final String? authorName;
  final int ameenCount;
  final int reportCount;
  final List<DuaWallAdminReportModel> reports;
  final DateTime createdAt;

  factory DuaWallAdminItemModel.fromJson(Json json) => DuaWallAdminItemModel(
    id: json['id'] as String,
    body: (json['body'] as String?) ?? '',
    language: (json['language'] as String?) ?? 'en',
    isAnonymous: json['is_anonymous'] == true,
    status: (json['status'] as String?) ?? 'under_review',
    authorId: (json['author_id'] as String?) ?? '',
    authorName: json['author_name'] as String?,
    ameenCount: (json['ameen_count'] as num?)?.toInt() ?? 0,
    reportCount: (json['report_count'] as num?)?.toInt() ?? 0,
    reports: [
      for (final r in (json['reports'] as List? ?? const []))
        DuaWallAdminReportModel.fromJson((r as Map).cast<String, dynamic>()),
    ],
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
  );

  @override
  List<Object?> get props => [
    id,
    body,
    language,
    isAnonymous,
    status,
    authorId,
    authorName,
    ameenCount,
    reportCount,
    reports,
    createdAt,
  ];
}

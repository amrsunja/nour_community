import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// Where the user's Premium comes from.
enum PremiumSource {
  none,
  own,
  family;

  static PremiumSource fromString(String? v) => switch (v) {
        'own' => PremiumSource.own,
        'family' => PremiumSource.family,
        _ => PremiumSource.none,
      };
}

/// Server-computed Premium status (`fn_my_premium_status`). The app NEVER
/// decides access from it for server data — it's a display cache (02 §1).
class PremiumStatusModel extends Equatable {
  const PremiumStatusModel({
    this.isPremium = false,
    this.source = PremiumSource.none,
    this.expiresAt,
    this.plan,
    this.isFamilyOwner = false,
    this.familyGroupId,
    this.familyOwnerName,
    this.willRenew,
    this.inGracePeriod = false,
    this.billingIssue = false,
    this.isTrial = false,
    this.managementUrl,
    this.syncedAt,
    this.serverNow,
  });

  static const free = PremiumStatusModel();

  final bool isPremium;
  final PremiumSource source;

  /// End of the current access (null = no expiry / not premium).
  final DateTime? expiresAt;
  final String? plan;
  final bool isFamilyOwner;
  final String? familyGroupId;
  final String? familyOwnerName;
  final bool? willRenew;
  final bool inGracePeriod;
  final bool billingIssue;
  final bool isTrial;
  final String? managementUrl;

  /// Last RevenueCat → server sync for this user.
  final DateTime? syncedAt;

  /// Server clock at fetch time (to correct device clock skew).
  final DateTime? serverNow;

  bool get isFamilyPlan => plan == 'family_annual' || plan == 'family_monthly';
  bool get isInFamily => familyGroupId != null;
  bool get isFamilyMember => isInFamily && !isFamilyOwner && source != PremiumSource.own;

  /// Premium, honouring the expiry against a skew-corrected [now].
  bool isActiveAt(DateTime now) =>
      isPremium && (expiresAt == null || expiresAt!.isAfter(now));

  static DateTime? _date(Object? v) {
    if (v is! String || v.isEmpty || v == 'infinity') return null;
    return DateTime.tryParse(v)?.toUtc();
  }

  factory PremiumStatusModel.fromJson(Json json) => PremiumStatusModel(
        isPremium: json['is_premium'] == true,
        source: PremiumSource.fromString(json['source'] as String?),
        expiresAt: _date(json['expires_at']),
        plan: json['plan'] as String?,
        isFamilyOwner: json['is_family_owner'] == true,
        familyGroupId: json['family_group_id'] as String?,
        familyOwnerName: json['family_owner_name'] as String?,
        willRenew: json['will_renew'] as bool?,
        inGracePeriod: json['in_grace_period'] == true,
        billingIssue: json['billing_issue'] == true,
        isTrial: json['is_trial'] == true,
        managementUrl: json['management_url'] as String?,
        syncedAt: _date(json['synced_at']),
        serverNow: _date(json['server_now']),
      );

  /// Offline cache payload (R4.8): only what's needed to display.
  Json toCacheJson({required String userId, required DateTime fetchedAt}) => {
        'userId': userId,
        'isPremium': isPremium,
        'source': source.name,
        'expiresAt': expiresAt?.toIso8601String(),
        'fetchedAt': fetchedAt.toUtc().toIso8601String(),
      };

  @override
  List<Object?> get props => [
        isPremium,
        source,
        expiresAt,
        plan,
        isFamilyOwner,
        familyGroupId,
        familyOwnerName,
        willRenew,
        inGracePeriod,
        billingIssue,
        isTrial,
        managementUrl,
        syncedAt,
        serverNow,
      ];
}

/// Locally cached status for offline display — trusted at most
/// [maxAge] after [fetchedAt] and never beyond [expiresAt] (03 §7.4).
class CachedPremiumStatus extends Equatable {
  const CachedPremiumStatus({
    required this.userId,
    required this.isPremium,
    required this.source,
    required this.expiresAt,
    required this.fetchedAt,
  });

  static const maxAge = Duration(hours: 72);

  final String userId;
  final bool isPremium;
  final PremiumSource source;
  final DateTime? expiresAt;
  final DateTime fetchedAt;

  bool isUsableAt(DateTime now, {required String forUserId}) =>
      userId == forUserId &&
      isPremium &&
      now.difference(fetchedAt) <= maxAge &&
      (expiresAt == null || expiresAt!.isAfter(now));

  PremiumStatusModel toStatus() => PremiumStatusModel(
        isPremium: isPremium,
        source: source,
        expiresAt: expiresAt,
      );

  static CachedPremiumStatus? fromJson(Json? json) {
    if (json == null) return null;
    final fetched = DateTime.tryParse(json['fetchedAt'] as String? ?? '');
    final userId = json['userId'] as String?;
    if (fetched == null || userId == null) return null;
    return CachedPremiumStatus(
      userId: userId,
      isPremium: json['isPremium'] == true,
      source: PremiumSource.fromString(json['source'] as String?),
      expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? '')?.toUtc(),
      fetchedAt: fetched.toUtc(),
    );
  }

  @override
  List<Object?> get props => [userId, isPremium, source, expiresAt, fetchedAt];
}

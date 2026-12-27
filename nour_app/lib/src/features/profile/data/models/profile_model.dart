import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/enums/account_type.dart';
import 'package:nour/src/core/utils/enums/gender_type.dart';
import 'package:nour/src/core/utils/enums/level_type.dart';
import 'package:nour/src/core/utils/typedefs.dart';

// ignore: must_be_immutable
class ProfileModel extends Equatable {
  final String id;
  String? name;
  String? avatar;
  GenderType? gender;
  LevelType? level;
  bool onboardingCompleted;
  int lastOnboardingScreen;
  int dailyPracticeTime;

  /// Capped at 7 by the server ("x/7" pill). The real length is [streakDays].
  final int currentStreak;

  /// Full number of consecutive days, ending at [lastStreakDate].
  final int streakDays;
  final DateTime? lastStreakDate;
  final int earnedAjrCount;
  final bool isAdmin;
  /// Worshipper (default) or mosque manager — drives the whole routing (§3).
  final AccountType accountType;
  final String? countryCode;
  /// Per-kind push toggles; a missing key means enabled.
  final Map<String, dynamic> pushPrefs;
  /// Set server-side (fn_mark_onboarding_paywall_shown) — the end-of-
  /// onboarding paywall is shown once in a lifetime (04 §4).
  final DateTime? onboardingPaywallShownAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ProfileModel({
    required this.id,
    required this.name,
    required this.avatar,
    required this.gender,
    required this.level,
    required this.onboardingCompleted,
    required this.lastOnboardingScreen,
    required this.dailyPracticeTime,
    required this.currentStreak,
    int? streakDays,
    required this.lastStreakDate,
    required this.earnedAjrCount,
    required this.isAdmin,
    this.accountType = AccountType.user,
    this.countryCode,
    this.pushPrefs = const {},
    this.onboardingPaywallShownAt,
    required this.createdAt,
    required this.updatedAt,
  }) : streakDays = streakDays ?? currentStreak;

  bool get isMosqueAccount => accountType == AccountType.mosque;

  bool pushEnabled(String kind) => pushPrefs[kind] != false;

  factory ProfileModel.fromJson(Json json) => ProfileModel(
    id: json['id'],
    name: json['name'],
    avatar: json['avatar_url'],
    gender: json['gender'] == null ? null : GenderType.fromString(json['gender']),
    level: json['level'] == null ? null : LevelType.fromString(json['level']),
    onboardingCompleted: json['onboarding_completed'],
    lastOnboardingScreen: json['last_onboarding_screen'],
    dailyPracticeTime: json['daily_practice_time'],
    currentStreak: json['current_streak'],
    // Absent on a server without the streak_days migration.
    streakDays: json['streak_days'] as int?,
    lastStreakDate: DateTime.tryParse(json['last_streak_date'] ?? ''),
    earnedAjrCount: json['earned_ajr_count'],
    isAdmin: json['is_admin'] ?? false,
    accountType: AccountType.fromString(json['account_type'] as String?),
    countryCode: json['country_code'] as String?,
    pushPrefs: (json['push_prefs'] as Map?)?.cast<String, dynamic>() ?? const {},
    onboardingPaywallShownAt: DateTime.tryParse(json['onboarding_paywall_shown_at'] as String? ?? ''),
    createdAt: DateTime.tryParse(json['created_at'] ?? ''),
    updatedAt: DateTime.tryParse(json['updated_at'] ?? ''),
  );

  /// Returns a NEW instance so Riverpod `select()` listeners actually fire.
  /// (Mutating `avatar` in place kept the same object identity and could leave
  /// the avatar widgets showing stale initials.)
  ProfileModel copyWith({
    String? name,
    String? avatar,
    bool clearAvatar = false,
    GenderType? gender,
    LevelType? level,
    bool? onboardingCompleted,
    int? lastOnboardingScreen,
    int? dailyPracticeTime,
    int? currentStreak,
    int? streakDays,
    DateTime? lastStreakDate,
    int? earnedAjrCount,
    bool? isAdmin,
    AccountType? accountType,
    String? countryCode,
    Map<String, dynamic>? pushPrefs,
    DateTime? onboardingPaywallShownAt,
  }) {
    return ProfileModel(
      id: id,
      name: name ?? this.name,
      avatar: clearAvatar ? null : (avatar ?? this.avatar),
      gender: gender ?? this.gender,
      level: level ?? this.level,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      lastOnboardingScreen: lastOnboardingScreen ?? this.lastOnboardingScreen,
      dailyPracticeTime: dailyPracticeTime ?? this.dailyPracticeTime,
      currentStreak: currentStreak ?? this.currentStreak,
      streakDays: streakDays ?? this.streakDays,
      lastStreakDate: lastStreakDate ?? this.lastStreakDate,
      earnedAjrCount: earnedAjrCount ?? this.earnedAjrCount,
      isAdmin: isAdmin ?? this.isAdmin,
      accountType: accountType ?? this.accountType,
      countryCode: countryCode ?? this.countryCode,
      pushPrefs: pushPrefs ?? this.pushPrefs,
      onboardingPaywallShownAt: onboardingPaywallShownAt ?? this.onboardingPaywallShownAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    avatar,
    gender,
    level,
    onboardingCompleted,
    lastOnboardingScreen,
    dailyPracticeTime,
    currentStreak,
    streakDays,
    lastStreakDate,
    earnedAjrCount,
    isAdmin,
    accountType,
    countryCode,
    pushPrefs,
    onboardingPaywallShownAt,
    createdAt,
    updatedAt,
  ];
}

// dart format width=80
// GENERATED CODE - DO NOT MODIFY BY HAND

// **************************************************************************
// AutoRouterGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:auto_route/auto_route.dart' as _i93;
import 'package:flutter/foundation.dart' as _i98;
import 'package:flutter/material.dart' as _i94;
import 'package:nour/src/core/routing/navigation_services.dart' as _i99;
import 'package:nour/src/features/adhkar/ui/pages/adhkar_detail_page.dart'
    as _i2;
import 'package:nour/src/features/adhkar/ui/pages/adhkars_list_page.dart'
    as _i3;
import 'package:nour/src/features/admin/ui/pages/admin_dashboard_page.dart'
    as _i4;
import 'package:nour/src/features/auth/ui/pages/profile_type_page.dart' as _i68;
import 'package:nour/src/features/auth/ui/pages/sign_in_page.dart' as _i81;
import 'package:nour/src/features/auth/ui/pages/sign_up_page.dart' as _i82;
import 'package:nour/src/features/auth/ui/pages/welcome_page.dart' as _i89;
import 'package:nour/src/features/dashboard/ui/pages/dashboard_page.dart'
    as _i10;
import 'package:nour/src/features/dhikr/ui/pages/dhikr_page.dart' as _i12;
import 'package:nour/src/features/dhikr/ui/pages/dhikrs_list_page.dart' as _i13;
import 'package:nour/src/features/dua/ui/pages/daily_dua_page.dart' as _i9;
import 'package:nour/src/features/dua/ui/pages/dua_detail_page.dart' as _i15;
import 'package:nour/src/features/dua/ui/pages/dua_list_page.dart' as _i16;
import 'package:nour/src/features/dua_wall/data/models/dua_wall_my_dua_model.dart'
    as _i95;
import 'package:nour/src/features/dua_wall/data/models/dua_wall_post_model.dart'
    as _i96;
import 'package:nour/src/features/dua_wall/ui/pages/dua_wall_create_page.dart'
    as _i17;
import 'package:nour/src/features/dua_wall/ui/pages/dua_wall_mine_page.dart'
    as _i18;
import 'package:nour/src/features/dua_wall/ui/pages/dua_wall_page.dart' as _i19;
import 'package:nour/src/features/dua_wall/ui/pages/dua_wall_shared_page.dart'
    as _i20;
import 'package:nour/src/features/family/ui/pages/family_hub_page.dart' as _i21;
import 'package:nour/src/features/family/ui/pages/family_join_page.dart'
    as _i22;
import 'package:nour/src/features/family/ui/pages/family_scan_page.dart'
    as _i23;
import 'package:nour/src/features/hadith/ui/pages/hadith_collection_detail_page.dart'
    as _i26;
import 'package:nour/src/features/hadith/ui/pages/hadith_detail_page.dart'
    as _i27;
import 'package:nour/src/features/home/dashboard_router_route.dart' as _i11;
import 'package:nour/src/features/home/home_page.dart' as _i28;
import 'package:nour/src/features/home/home_router_page.dart' as _i29;
import 'package:nour/src/features/home/impact_router_route.dart' as _i32;
import 'package:nour/src/features/home/source_router_page.dart' as _i84;
import 'package:nour/src/features/home/tools_router_route.dart' as _i87;
import 'package:nour/src/features/impact/ui/pages/impact_page.dart' as _i30;
import 'package:nour/src/features/impact/ui/pages/impact_project_detail_page.dart'
    as _i31;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_campaign_form_page.dart'
    as _i35;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_campaign_page.dart'
    as _i36;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_campaigns_page.dart'
    as _i37;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_community_page.dart'
    as _i38;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_create_post_page.dart'
    as _i39;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_dashboard_page.dart'
    as _i40;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_donors_page.dart'
    as _i41;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_edit_profile_page.dart'
    as _i42;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_fundraising_settings_page.dart'
    as _i43;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_mosque_page.dart'
    as _i44;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_notifications_page.dart'
    as _i45;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_post_form_page.dart'
    as _i46;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_receipts_page.dart'
    as _i47;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_sadaqa_settings_page.dart'
    as _i48;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_shell_page.dart'
    as _i49;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_stripe_page.dart'
    as _i50;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_admin_tax_settings_page.dart'
    as _i51;
import 'package:nour/src/features/mosque_admin/ui/pages/mosque_settings_page.dart'
    as _i60;
import 'package:nour/src/features/mosque_onboarding/ui/pages/mosque_onboarding_page.dart'
    as _i55;
import 'package:nour/src/features/mosque_onboarding/ui/pages/mosque_review_page.dart'
    as _i57;
import 'package:nour/src/features/mosques/ui/pages/mosque_become_member_page.dart'
    as _i52;
import 'package:nour/src/features/mosques/ui/pages/mosque_campaign_page.dart'
    as _i53;
import 'package:nour/src/features/mosques/ui/pages/mosque_checkout_page.dart'
    as _i54;
import 'package:nour/src/features/mosques/ui/pages/mosque_profile_page.dart'
    as _i56;
import 'package:nour/src/features/mosques/ui/pages/mosque_reward_page.dart'
    as _i58;
import 'package:nour/src/features/mosques/ui/pages/mosque_search_page.dart'
    as _i59;
import 'package:nour/src/features/notifications/ui/pages/push_settings_page.dart'
    as _i69;
import 'package:nour/src/features/onboarding/ui/pages/onboarding_page.dart'
    as _i62;
import 'package:nour/src/features/payments/ui/pages/checkout_page.dart' as _i7;
import 'package:nour/src/features/payments/ui/pages/donation_reward_page.dart'
    as _i14;
import 'package:nour/src/features/payments/ui/pages/my_donations_page.dart'
    as _i61;
import 'package:nour/src/features/payments/ui/pages/zakat_checkout_page.dart'
    as _i91;
import 'package:nour/src/features/payments/ui/pages/zakat_reward_page.dart'
    as _i92;
import 'package:nour/src/features/premium/ui/pages/manage_subscription_page.dart'
    as _i34;
import 'package:nour/src/features/premium/ui/pages/paywall_page.dart' as _i63;
import 'package:nour/src/features/premium/ui/pages/premium_welcome_page.dart'
    as _i65;
import 'package:nour/src/features/profile/ui/pages/account_information_page.dart'
    as _i1;
import 'package:nour/src/features/profile/ui/pages/favorites_page.dart' as _i25;
import 'package:nour/src/features/profile/ui/pages/profile_page.dart' as _i66;
import 'package:nour/src/features/profile/ui/pages/profile_statistics_page.dart'
    as _i67;
import 'package:nour/src/features/profile/ui/pages/reward_daily_dhikr_page.dart'
    as _i77;
import 'package:nour/src/features/profile/ui/pages/reward_streak_page.dart'
    as _i78;
import 'package:nour/src/features/quiz/ui/pages/quiz_page.dart' as _i74;
import 'package:nour/src/features/quiz_history/data/models/quiz_history_models.dart'
    as _i97;
import 'package:nour/src/features/quiz_history/ui/pages/quiz_history_game_page.dart'
    as _i71;
import 'package:nour/src/features/quiz_history/ui/pages/quiz_history_map_page.dart'
    as _i72;
import 'package:nour/src/features/quiz_history/ui/pages/quiz_history_universes_page.dart'
    as _i73;
import 'package:nour/src/features/quran/ui/pages/ayah_reader_page.dart' as _i5;
import 'package:nour/src/features/quran/ui/pages/daily_ayah_page.dart' as _i8;
import 'package:nour/src/features/quran/ui/pages/surah_detail_page.dart'
    as _i85;
import 'package:nour/src/features/quran_player/ui/pages/quran_player_page.dart'
    as _i75;
import 'package:nour/src/features/root_page.dart' as _i79;
import 'package:nour/src/features/settings/ui/pages/favorite_reciter_page.dart'
    as _i24;
import 'package:nour/src/features/settings/ui/pages/language_page.dart' as _i33;
import 'package:nour/src/features/settings/ui/pages/reminders_page.dart'
    as _i76;
import 'package:nour/src/features/settings/ui/pages/settings_page.dart' as _i80;
import 'package:nour/src/features/source/ui/pages/source_page.dart' as _i83;
import 'package:nour/src/features/tools/ui/pages/calendar_page.dart' as _i6;
import 'package:nour/src/features/tools/ui/pages/prayer_times_page.dart'
    as _i64;
import 'package:nour/src/features/tools/ui/pages/qibla_finder_page.dart'
    as _i70;
import 'package:nour/src/features/tools/ui/pages/tools_page.dart' as _i86;
import 'package:nour/src/features/tools/ui/pages/zakat_calculator_page.dart'
    as _i90;
import 'package:nour/src/features/webview/ui/pages/web_view_page.dart' as _i88;

/// generated route for
/// [_i1.AccountInformationPage]
class AccountInformationRoute extends _i93.PageRouteInfo<void> {
  const AccountInformationRoute({List<_i93.PageRouteInfo>? children})
    : super(AccountInformationRoute.name, initialChildren: children);

  static const String name = 'AccountInformationRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i1.AccountInformationPage();
    },
  );
}

/// generated route for
/// [_i2.AdhkarDetailPage]
class AdhkarDetailRoute extends _i93.PageRouteInfo<AdhkarDetailRouteArgs> {
  AdhkarDetailRoute({
    _i94.Key? key,
    required int subcategoryId,
    int? initialAdhkarId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         AdhkarDetailRoute.name,
         args: AdhkarDetailRouteArgs(
           key: key,
           subcategoryId: subcategoryId,
           initialAdhkarId: initialAdhkarId,
         ),
         rawPathParams: {'id': subcategoryId},
         rawQueryParams: {'adhkarId': initialAdhkarId},
         initialChildren: children,
       );

  static const String name = 'AdhkarDetailRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<AdhkarDetailRouteArgs>(
        orElse: () => AdhkarDetailRouteArgs(
          subcategoryId: pathParams.getInt('id'),
          initialAdhkarId: queryParams.optInt('adhkarId'),
        ),
      );
      return _i2.AdhkarDetailPage(
        key: args.key,
        subcategoryId: args.subcategoryId,
        initialAdhkarId: args.initialAdhkarId,
      );
    },
  );
}

class AdhkarDetailRouteArgs {
  const AdhkarDetailRouteArgs({
    this.key,
    required this.subcategoryId,
    this.initialAdhkarId,
  });

  final _i94.Key? key;

  final int subcategoryId;

  final int? initialAdhkarId;

  @override
  String toString() {
    return 'AdhkarDetailRouteArgs{key: $key, subcategoryId: $subcategoryId, initialAdhkarId: $initialAdhkarId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AdhkarDetailRouteArgs) return false;
    return key == other.key &&
        subcategoryId == other.subcategoryId &&
        initialAdhkarId == other.initialAdhkarId;
  }

  @override
  int get hashCode =>
      key.hashCode ^ subcategoryId.hashCode ^ initialAdhkarId.hashCode;
}

/// generated route for
/// [_i3.AdhkarsListPage]
class AdhkarsListRoute extends _i93.PageRouteInfo<void> {
  const AdhkarsListRoute({List<_i93.PageRouteInfo>? children})
    : super(AdhkarsListRoute.name, initialChildren: children);

  static const String name = 'AdhkarsListRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i3.AdhkarsListPage();
    },
  );
}

/// generated route for
/// [_i4.AdminDashboardPage]
class AdminDashboardRoute extends _i93.PageRouteInfo<void> {
  const AdminDashboardRoute({List<_i93.PageRouteInfo>? children})
    : super(AdminDashboardRoute.name, initialChildren: children);

  static const String name = 'AdminDashboardRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i4.AdminDashboardPage();
    },
  );
}

/// generated route for
/// [_i5.AyahReaderPage]
class AyahReaderRoute extends _i93.PageRouteInfo<AyahReaderRouteArgs> {
  AyahReaderRoute({
    _i94.Key? key,
    required int surahNumber,
    int initialAyah = 1,
    bool recordProgress = true,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         AyahReaderRoute.name,
         args: AyahReaderRouteArgs(
           key: key,
           surahNumber: surahNumber,
           initialAyah: initialAyah,
           recordProgress: recordProgress,
         ),
         rawPathParams: {'surahId': surahNumber, 'ayahId': initialAyah},
         rawQueryParams: {'recordProgress': recordProgress},
         initialChildren: children,
       );

  static const String name = 'AyahReaderRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<AyahReaderRouteArgs>(
        orElse: () => AyahReaderRouteArgs(
          surahNumber: pathParams.getInt('surahId'),
          initialAyah: pathParams.getInt('ayahId', 1),
          recordProgress: queryParams.getBool('recordProgress', true),
        ),
      );
      return _i5.AyahReaderPage(
        key: args.key,
        surahNumber: args.surahNumber,
        initialAyah: args.initialAyah,
        recordProgress: args.recordProgress,
      );
    },
  );
}

class AyahReaderRouteArgs {
  const AyahReaderRouteArgs({
    this.key,
    required this.surahNumber,
    this.initialAyah = 1,
    this.recordProgress = true,
  });

  final _i94.Key? key;

  final int surahNumber;

  final int initialAyah;

  final bool recordProgress;

  @override
  String toString() {
    return 'AyahReaderRouteArgs{key: $key, surahNumber: $surahNumber, initialAyah: $initialAyah, recordProgress: $recordProgress}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AyahReaderRouteArgs) return false;
    return key == other.key &&
        surahNumber == other.surahNumber &&
        initialAyah == other.initialAyah &&
        recordProgress == other.recordProgress;
  }

  @override
  int get hashCode =>
      key.hashCode ^
      surahNumber.hashCode ^
      initialAyah.hashCode ^
      recordProgress.hashCode;
}

/// generated route for
/// [_i6.CalendarPage]
class CalendarRoute extends _i93.PageRouteInfo<void> {
  const CalendarRoute({List<_i93.PageRouteInfo>? children})
    : super(CalendarRoute.name, initialChildren: children);

  static const String name = 'CalendarRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i6.CalendarPage();
    },
  );
}

/// generated route for
/// [_i7.CheckoutPage]
class CheckoutRoute extends _i93.PageRouteInfo<CheckoutRouteArgs> {
  CheckoutRoute({
    _i94.Key? key,
    required int projectId,
    double amount = 10,
    String frequency = 'oneTime',
    bool isZakat = false,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         CheckoutRoute.name,
         args: CheckoutRouteArgs(
           key: key,
           projectId: projectId,
           amount: amount,
           frequency: frequency,
           isZakat: isZakat,
         ),
         rawPathParams: {'projectId': projectId},
         rawQueryParams: {
           'amount': amount,
           'frequency': frequency,
           'zakat': isZakat,
         },
         initialChildren: children,
       );

  static const String name = 'CheckoutRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<CheckoutRouteArgs>(
        orElse: () => CheckoutRouteArgs(
          projectId: pathParams.getInt('projectId'),
          amount: queryParams.getDouble('amount', 10),
          frequency: queryParams.getString('frequency', 'oneTime'),
          isZakat: queryParams.getBool('zakat', false),
        ),
      );
      return _i7.CheckoutPage(
        key: args.key,
        projectId: args.projectId,
        amount: args.amount,
        frequency: args.frequency,
        isZakat: args.isZakat,
      );
    },
  );
}

class CheckoutRouteArgs {
  const CheckoutRouteArgs({
    this.key,
    required this.projectId,
    this.amount = 10,
    this.frequency = 'oneTime',
    this.isZakat = false,
  });

  final _i94.Key? key;

  final int projectId;

  final double amount;

  final String frequency;

  final bool isZakat;

  @override
  String toString() {
    return 'CheckoutRouteArgs{key: $key, projectId: $projectId, amount: $amount, frequency: $frequency, isZakat: $isZakat}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CheckoutRouteArgs) return false;
    return key == other.key &&
        projectId == other.projectId &&
        amount == other.amount &&
        frequency == other.frequency &&
        isZakat == other.isZakat;
  }

  @override
  int get hashCode =>
      key.hashCode ^
      projectId.hashCode ^
      amount.hashCode ^
      frequency.hashCode ^
      isZakat.hashCode;
}

/// generated route for
/// [_i8.DailyAyahPage]
class DailyAyahRoute extends _i93.PageRouteInfo<void> {
  const DailyAyahRoute({List<_i93.PageRouteInfo>? children})
    : super(DailyAyahRoute.name, initialChildren: children);

  static const String name = 'DailyAyahRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i8.DailyAyahPage();
    },
  );
}

/// generated route for
/// [_i9.DailyDuaPage]
class DailyDuaRoute extends _i93.PageRouteInfo<void> {
  const DailyDuaRoute({List<_i93.PageRouteInfo>? children})
    : super(DailyDuaRoute.name, initialChildren: children);

  static const String name = 'DailyDuaRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i9.DailyDuaPage();
    },
  );
}

/// generated route for
/// [_i10.DashboardPage]
class DashboardRoute extends _i93.PageRouteInfo<void> {
  const DashboardRoute({List<_i93.PageRouteInfo>? children})
    : super(DashboardRoute.name, initialChildren: children);

  static const String name = 'DashboardRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i10.DashboardPage();
    },
  );
}

/// generated route for
/// [_i11.DashboardRouterPage]
class DashboardRouterRoute extends _i93.PageRouteInfo<void> {
  const DashboardRouterRoute({List<_i93.PageRouteInfo>? children})
    : super(DashboardRouterRoute.name, initialChildren: children);

  static const String name = 'DashboardRouterRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i11.DashboardRouterPage();
    },
  );
}

/// generated route for
/// [_i12.DhikrPage]
class DhikrRoute extends _i93.PageRouteInfo<DhikrRouteArgs> {
  DhikrRoute({
    _i94.Key? key,
    int selectedId = 0,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         DhikrRoute.name,
         args: DhikrRouteArgs(key: key, selectedId: selectedId),
         rawQueryParams: {'id': selectedId},
         initialChildren: children,
       );

  static const String name = 'DhikrRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<DhikrRouteArgs>(
        orElse: () => DhikrRouteArgs(selectedId: queryParams.getInt('id', 0)),
      );
      return _i12.DhikrPage(key: args.key, selectedId: args.selectedId);
    },
  );
}

class DhikrRouteArgs {
  const DhikrRouteArgs({this.key, this.selectedId = 0});

  final _i94.Key? key;

  final int selectedId;

  @override
  String toString() {
    return 'DhikrRouteArgs{key: $key, selectedId: $selectedId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DhikrRouteArgs) return false;
    return key == other.key && selectedId == other.selectedId;
  }

  @override
  int get hashCode => key.hashCode ^ selectedId.hashCode;
}

/// generated route for
/// [_i13.DhikrsListPage]
class DhikrsListRoute extends _i93.PageRouteInfo<void> {
  const DhikrsListRoute({List<_i93.PageRouteInfo>? children})
    : super(DhikrsListRoute.name, initialChildren: children);

  static const String name = 'DhikrsListRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i13.DhikrsListPage();
    },
  );
}

/// generated route for
/// [_i14.DonationRewardPage]
class DonationRewardRoute extends _i93.PageRouteInfo<DonationRewardRouteArgs> {
  DonationRewardRoute({
    _i94.Key? key,
    required int projectId,
    double amount = 0,
    String frequency = 'oneTime',
    List<_i93.PageRouteInfo>? children,
  }) : super(
         DonationRewardRoute.name,
         args: DonationRewardRouteArgs(
           key: key,
           projectId: projectId,
           amount: amount,
           frequency: frequency,
         ),
         rawPathParams: {'projectId': projectId},
         rawQueryParams: {'amount': amount, 'frequency': frequency},
         initialChildren: children,
       );

  static const String name = 'DonationRewardRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<DonationRewardRouteArgs>(
        orElse: () => DonationRewardRouteArgs(
          projectId: pathParams.getInt('projectId'),
          amount: queryParams.getDouble('amount', 0),
          frequency: queryParams.getString('frequency', 'oneTime'),
        ),
      );
      return _i14.DonationRewardPage(
        key: args.key,
        projectId: args.projectId,
        amount: args.amount,
        frequency: args.frequency,
      );
    },
  );
}

class DonationRewardRouteArgs {
  const DonationRewardRouteArgs({
    this.key,
    required this.projectId,
    this.amount = 0,
    this.frequency = 'oneTime',
  });

  final _i94.Key? key;

  final int projectId;

  final double amount;

  final String frequency;

  @override
  String toString() {
    return 'DonationRewardRouteArgs{key: $key, projectId: $projectId, amount: $amount, frequency: $frequency}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DonationRewardRouteArgs) return false;
    return key == other.key &&
        projectId == other.projectId &&
        amount == other.amount &&
        frequency == other.frequency;
  }

  @override
  int get hashCode =>
      key.hashCode ^ projectId.hashCode ^ amount.hashCode ^ frequency.hashCode;
}

/// generated route for
/// [_i15.DuaDetailPage]
class DuaDetailRoute extends _i93.PageRouteInfo<DuaDetailRouteArgs> {
  DuaDetailRoute({
    _i94.Key? key,
    required int initialDuaId,
    bool recordProgress = true,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         DuaDetailRoute.name,
         args: DuaDetailRouteArgs(
           key: key,
           initialDuaId: initialDuaId,
           recordProgress: recordProgress,
         ),
         rawPathParams: {'id': initialDuaId},
         rawQueryParams: {'recordProgress': recordProgress},
         initialChildren: children,
       );

  static const String name = 'DuaDetailRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<DuaDetailRouteArgs>(
        orElse: () => DuaDetailRouteArgs(
          initialDuaId: pathParams.getInt('id'),
          recordProgress: queryParams.getBool('recordProgress', true),
        ),
      );
      return _i15.DuaDetailPage(
        key: args.key,
        initialDuaId: args.initialDuaId,
        recordProgress: args.recordProgress,
      );
    },
  );
}

class DuaDetailRouteArgs {
  const DuaDetailRouteArgs({
    this.key,
    required this.initialDuaId,
    this.recordProgress = true,
  });

  final _i94.Key? key;

  final int initialDuaId;

  final bool recordProgress;

  @override
  String toString() {
    return 'DuaDetailRouteArgs{key: $key, initialDuaId: $initialDuaId, recordProgress: $recordProgress}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DuaDetailRouteArgs) return false;
    return key == other.key &&
        initialDuaId == other.initialDuaId &&
        recordProgress == other.recordProgress;
  }

  @override
  int get hashCode =>
      key.hashCode ^ initialDuaId.hashCode ^ recordProgress.hashCode;
}

/// generated route for
/// [_i16.DuaListPage]
class DuaListRoute extends _i93.PageRouteInfo<void> {
  const DuaListRoute({List<_i93.PageRouteInfo>? children})
    : super(DuaListRoute.name, initialChildren: children);

  static const String name = 'DuaListRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i16.DuaListPage();
    },
  );
}

/// generated route for
/// [_i17.DuaWallCreatePage]
class DuaWallCreateRoute extends _i93.PageRouteInfo<DuaWallCreateRouteArgs> {
  DuaWallCreateRoute({
    _i94.Key? key,
    _i95.DuaWallMyDuaModel? editing,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         DuaWallCreateRoute.name,
         args: DuaWallCreateRouteArgs(key: key, editing: editing),
         initialChildren: children,
       );

  static const String name = 'DuaWallCreateRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final args = data.argsAs<DuaWallCreateRouteArgs>(
        orElse: () => const DuaWallCreateRouteArgs(),
      );
      return _i17.DuaWallCreatePage(key: args.key, editing: args.editing);
    },
  );
}

class DuaWallCreateRouteArgs {
  const DuaWallCreateRouteArgs({this.key, this.editing});

  final _i94.Key? key;

  final _i95.DuaWallMyDuaModel? editing;

  @override
  String toString() {
    return 'DuaWallCreateRouteArgs{key: $key, editing: $editing}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DuaWallCreateRouteArgs) return false;
    return key == other.key && editing == other.editing;
  }

  @override
  int get hashCode => key.hashCode ^ editing.hashCode;
}

/// generated route for
/// [_i18.DuaWallMinePage]
class DuaWallMineRoute extends _i93.PageRouteInfo<void> {
  const DuaWallMineRoute({List<_i93.PageRouteInfo>? children})
    : super(DuaWallMineRoute.name, initialChildren: children);

  static const String name = 'DuaWallMineRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i18.DuaWallMinePage();
    },
  );
}

/// generated route for
/// [_i19.DuaWallPage]
class DuaWallRoute extends _i93.PageRouteInfo<DuaWallRouteArgs> {
  DuaWallRoute({
    _i94.Key? key,
    _i96.DuaWallPostModel? initialDua,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         DuaWallRoute.name,
         args: DuaWallRouteArgs(key: key, initialDua: initialDua),
         initialChildren: children,
       );

  static const String name = 'DuaWallRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final args = data.argsAs<DuaWallRouteArgs>(
        orElse: () => const DuaWallRouteArgs(),
      );
      return _i19.DuaWallPage(key: args.key, initialDua: args.initialDua);
    },
  );
}

class DuaWallRouteArgs {
  const DuaWallRouteArgs({this.key, this.initialDua});

  final _i94.Key? key;

  final _i96.DuaWallPostModel? initialDua;

  @override
  String toString() {
    return 'DuaWallRouteArgs{key: $key, initialDua: $initialDua}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DuaWallRouteArgs) return false;
    return key == other.key && initialDua == other.initialDua;
  }

  @override
  int get hashCode => key.hashCode ^ initialDua.hashCode;
}

/// generated route for
/// [_i20.DuaWallSharedPage]
class DuaWallSharedRoute extends _i93.PageRouteInfo<DuaWallSharedRouteArgs> {
  DuaWallSharedRoute({
    _i94.Key? key,
    required _i95.DuaWallMyDuaModel dua,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         DuaWallSharedRoute.name,
         args: DuaWallSharedRouteArgs(key: key, dua: dua),
         initialChildren: children,
       );

  static const String name = 'DuaWallSharedRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final args = data.argsAs<DuaWallSharedRouteArgs>();
      return _i20.DuaWallSharedPage(key: args.key, dua: args.dua);
    },
  );
}

class DuaWallSharedRouteArgs {
  const DuaWallSharedRouteArgs({this.key, required this.dua});

  final _i94.Key? key;

  final _i95.DuaWallMyDuaModel dua;

  @override
  String toString() {
    return 'DuaWallSharedRouteArgs{key: $key, dua: $dua}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DuaWallSharedRouteArgs) return false;
    return key == other.key && dua == other.dua;
  }

  @override
  int get hashCode => key.hashCode ^ dua.hashCode;
}

/// generated route for
/// [_i21.FamilyHubPage]
class FamilyHubRoute extends _i93.PageRouteInfo<FamilyHubRouteArgs> {
  FamilyHubRoute({
    _i94.Key? key,
    bool openInvite = false,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         FamilyHubRoute.name,
         args: FamilyHubRouteArgs(key: key, openInvite: openInvite),
         rawQueryParams: {'invite': openInvite},
         initialChildren: children,
       );

  static const String name = 'FamilyHubRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<FamilyHubRouteArgs>(
        orElse: () => FamilyHubRouteArgs(
          openInvite: queryParams.getBool('invite', false),
        ),
      );
      return _i21.FamilyHubPage(key: args.key, openInvite: args.openInvite);
    },
  );
}

class FamilyHubRouteArgs {
  const FamilyHubRouteArgs({this.key, this.openInvite = false});

  final _i94.Key? key;

  final bool openInvite;

  @override
  String toString() {
    return 'FamilyHubRouteArgs{key: $key, openInvite: $openInvite}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FamilyHubRouteArgs) return false;
    return key == other.key && openInvite == other.openInvite;
  }

  @override
  int get hashCode => key.hashCode ^ openInvite.hashCode;
}

/// generated route for
/// [_i22.FamilyJoinPage]
class FamilyJoinRoute extends _i93.PageRouteInfo<FamilyJoinRouteArgs> {
  FamilyJoinRoute({
    _i94.Key? key,
    String? code,
    String entry = 'typed',
    List<_i93.PageRouteInfo>? children,
  }) : super(
         FamilyJoinRoute.name,
         args: FamilyJoinRouteArgs(key: key, code: code, entry: entry),
         rawQueryParams: {'code': code, 'entry': entry},
         initialChildren: children,
       );

  static const String name = 'FamilyJoinRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<FamilyJoinRouteArgs>(
        orElse: () => FamilyJoinRouteArgs(
          code: queryParams.optString('code'),
          entry: queryParams.getString('entry', 'typed'),
        ),
      );
      return _i22.FamilyJoinPage(
        key: args.key,
        code: args.code,
        entry: args.entry,
      );
    },
  );
}

class FamilyJoinRouteArgs {
  const FamilyJoinRouteArgs({this.key, this.code, this.entry = 'typed'});

  final _i94.Key? key;

  final String? code;

  final String entry;

  @override
  String toString() {
    return 'FamilyJoinRouteArgs{key: $key, code: $code, entry: $entry}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FamilyJoinRouteArgs) return false;
    return key == other.key && code == other.code && entry == other.entry;
  }

  @override
  int get hashCode => key.hashCode ^ code.hashCode ^ entry.hashCode;
}

/// generated route for
/// [_i23.FamilyScanPage]
class FamilyScanRoute extends _i93.PageRouteInfo<void> {
  const FamilyScanRoute({List<_i93.PageRouteInfo>? children})
    : super(FamilyScanRoute.name, initialChildren: children);

  static const String name = 'FamilyScanRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i23.FamilyScanPage();
    },
  );
}

/// generated route for
/// [_i24.FavoriteReciterPage]
class FavoriteReciterRoute extends _i93.PageRouteInfo<void> {
  const FavoriteReciterRoute({List<_i93.PageRouteInfo>? children})
    : super(FavoriteReciterRoute.name, initialChildren: children);

  static const String name = 'FavoriteReciterRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i24.FavoriteReciterPage();
    },
  );
}

/// generated route for
/// [_i25.FavoritesPage]
class FavoritesRoute extends _i93.PageRouteInfo<void> {
  const FavoritesRoute({List<_i93.PageRouteInfo>? children})
    : super(FavoritesRoute.name, initialChildren: children);

  static const String name = 'FavoritesRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i25.FavoritesPage();
    },
  );
}

/// generated route for
/// [_i26.HadithCollectionDetailPage]
class HadithCollectionDetailRoute
    extends _i93.PageRouteInfo<HadithCollectionDetailRouteArgs> {
  HadithCollectionDetailRoute({
    _i94.Key? key,
    required int collectionId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         HadithCollectionDetailRoute.name,
         args: HadithCollectionDetailRouteArgs(
           key: key,
           collectionId: collectionId,
         ),
         rawPathParams: {'id': collectionId},
         initialChildren: children,
       );

  static const String name = 'HadithCollectionDetailRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<HadithCollectionDetailRouteArgs>(
        orElse: () => HadithCollectionDetailRouteArgs(
          collectionId: pathParams.getInt('id'),
        ),
      );
      return _i26.HadithCollectionDetailPage(
        key: args.key,
        collectionId: args.collectionId,
      );
    },
  );
}

class HadithCollectionDetailRouteArgs {
  const HadithCollectionDetailRouteArgs({this.key, required this.collectionId});

  final _i94.Key? key;

  final int collectionId;

  @override
  String toString() {
    return 'HadithCollectionDetailRouteArgs{key: $key, collectionId: $collectionId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! HadithCollectionDetailRouteArgs) return false;
    return key == other.key && collectionId == other.collectionId;
  }

  @override
  int get hashCode => key.hashCode ^ collectionId.hashCode;
}

/// generated route for
/// [_i27.HadithDetailPage]
class HadithDetailRoute extends _i93.PageRouteInfo<HadithDetailRouteArgs> {
  HadithDetailRoute({
    _i94.Key? key,
    required int collectionId,
    required int initialHadithId,
    bool recordProgress = true,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         HadithDetailRoute.name,
         args: HadithDetailRouteArgs(
           key: key,
           collectionId: collectionId,
           initialHadithId: initialHadithId,
           recordProgress: recordProgress,
         ),
         rawPathParams: {
           'collectionId': collectionId,
           'hadithId': initialHadithId,
         },
         rawQueryParams: {'recordProgress': recordProgress},
         initialChildren: children,
       );

  static const String name = 'HadithDetailRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<HadithDetailRouteArgs>(
        orElse: () => HadithDetailRouteArgs(
          collectionId: pathParams.getInt('collectionId'),
          initialHadithId: pathParams.getInt('hadithId'),
          recordProgress: queryParams.getBool('recordProgress', true),
        ),
      );
      return _i27.HadithDetailPage(
        key: args.key,
        collectionId: args.collectionId,
        initialHadithId: args.initialHadithId,
        recordProgress: args.recordProgress,
      );
    },
  );
}

class HadithDetailRouteArgs {
  const HadithDetailRouteArgs({
    this.key,
    required this.collectionId,
    required this.initialHadithId,
    this.recordProgress = true,
  });

  final _i94.Key? key;

  final int collectionId;

  final int initialHadithId;

  final bool recordProgress;

  @override
  String toString() {
    return 'HadithDetailRouteArgs{key: $key, collectionId: $collectionId, initialHadithId: $initialHadithId, recordProgress: $recordProgress}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! HadithDetailRouteArgs) return false;
    return key == other.key &&
        collectionId == other.collectionId &&
        initialHadithId == other.initialHadithId &&
        recordProgress == other.recordProgress;
  }

  @override
  int get hashCode =>
      key.hashCode ^
      collectionId.hashCode ^
      initialHadithId.hashCode ^
      recordProgress.hashCode;
}

/// generated route for
/// [_i28.HomePage]
class HomeRoute extends _i93.PageRouteInfo<void> {
  const HomeRoute({List<_i93.PageRouteInfo>? children})
    : super(HomeRoute.name, initialChildren: children);

  static const String name = 'HomeRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i28.HomePage();
    },
  );
}

/// generated route for
/// [_i29.HomeRouterPage]
class HomeRouterRoute extends _i93.PageRouteInfo<void> {
  const HomeRouterRoute({List<_i93.PageRouteInfo>? children})
    : super(HomeRouterRoute.name, initialChildren: children);

  static const String name = 'HomeRouterRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i29.HomeRouterPage();
    },
  );
}

/// generated route for
/// [_i30.ImpactPage]
class ImpactRoute extends _i93.PageRouteInfo<void> {
  const ImpactRoute({List<_i93.PageRouteInfo>? children})
    : super(ImpactRoute.name, initialChildren: children);

  static const String name = 'ImpactRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i30.ImpactPage();
    },
  );
}

/// generated route for
/// [_i31.ImpactProjectDetailPage]
class ImpactProjectDetailRoute
    extends _i93.PageRouteInfo<ImpactProjectDetailRouteArgs> {
  ImpactProjectDetailRoute({
    _i94.Key? key,
    required int projectId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         ImpactProjectDetailRoute.name,
         args: ImpactProjectDetailRouteArgs(key: key, projectId: projectId),
         rawPathParams: {'id': projectId},
         initialChildren: children,
       );

  static const String name = 'ImpactProjectDetailRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<ImpactProjectDetailRouteArgs>(
        orElse: () =>
            ImpactProjectDetailRouteArgs(projectId: pathParams.getInt('id')),
      );
      return _i31.ImpactProjectDetailPage(
        key: args.key,
        projectId: args.projectId,
      );
    },
  );
}

class ImpactProjectDetailRouteArgs {
  const ImpactProjectDetailRouteArgs({this.key, required this.projectId});

  final _i94.Key? key;

  final int projectId;

  @override
  String toString() {
    return 'ImpactProjectDetailRouteArgs{key: $key, projectId: $projectId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ImpactProjectDetailRouteArgs) return false;
    return key == other.key && projectId == other.projectId;
  }

  @override
  int get hashCode => key.hashCode ^ projectId.hashCode;
}

/// generated route for
/// [_i32.ImpactRouterPage]
class ImpactRouterRoute extends _i93.PageRouteInfo<void> {
  const ImpactRouterRoute({List<_i93.PageRouteInfo>? children})
    : super(ImpactRouterRoute.name, initialChildren: children);

  static const String name = 'ImpactRouterRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i32.ImpactRouterPage();
    },
  );
}

/// generated route for
/// [_i33.LanguagePage]
class LanguageRoute extends _i93.PageRouteInfo<void> {
  const LanguageRoute({List<_i93.PageRouteInfo>? children})
    : super(LanguageRoute.name, initialChildren: children);

  static const String name = 'LanguageRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i33.LanguagePage();
    },
  );
}

/// generated route for
/// [_i34.ManageSubscriptionPage]
class ManageSubscriptionRoute extends _i93.PageRouteInfo<void> {
  const ManageSubscriptionRoute({List<_i93.PageRouteInfo>? children})
    : super(ManageSubscriptionRoute.name, initialChildren: children);

  static const String name = 'ManageSubscriptionRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i34.ManageSubscriptionPage();
    },
  );
}

/// generated route for
/// [_i35.MosqueAdminCampaignFormPage]
class MosqueAdminCampaignFormRoute
    extends _i93.PageRouteInfo<MosqueAdminCampaignFormRouteArgs> {
  MosqueAdminCampaignFormRoute({
    _i94.Key? key,
    int? campaignId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueAdminCampaignFormRoute.name,
         args: MosqueAdminCampaignFormRouteArgs(
           key: key,
           campaignId: campaignId,
         ),
         rawQueryParams: {'campaignId': campaignId},
         initialChildren: children,
       );

  static const String name = 'MosqueAdminCampaignFormRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<MosqueAdminCampaignFormRouteArgs>(
        orElse: () => MosqueAdminCampaignFormRouteArgs(
          campaignId: queryParams.optInt('campaignId'),
        ),
      );
      return _i35.MosqueAdminCampaignFormPage(
        key: args.key,
        campaignId: args.campaignId,
      );
    },
  );
}

class MosqueAdminCampaignFormRouteArgs {
  const MosqueAdminCampaignFormRouteArgs({this.key, this.campaignId});

  final _i94.Key? key;

  final int? campaignId;

  @override
  String toString() {
    return 'MosqueAdminCampaignFormRouteArgs{key: $key, campaignId: $campaignId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueAdminCampaignFormRouteArgs) return false;
    return key == other.key && campaignId == other.campaignId;
  }

  @override
  int get hashCode => key.hashCode ^ campaignId.hashCode;
}

/// generated route for
/// [_i36.MosqueAdminCampaignPage]
class MosqueAdminCampaignRoute
    extends _i93.PageRouteInfo<MosqueAdminCampaignRouteArgs> {
  MosqueAdminCampaignRoute({
    _i94.Key? key,
    required int campaignId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueAdminCampaignRoute.name,
         args: MosqueAdminCampaignRouteArgs(key: key, campaignId: campaignId),
         rawPathParams: {'campaignId': campaignId},
         initialChildren: children,
       );

  static const String name = 'MosqueAdminCampaignRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<MosqueAdminCampaignRouteArgs>(
        orElse: () => MosqueAdminCampaignRouteArgs(
          campaignId: pathParams.getInt('campaignId'),
        ),
      );
      return _i36.MosqueAdminCampaignPage(
        key: args.key,
        campaignId: args.campaignId,
      );
    },
  );
}

class MosqueAdminCampaignRouteArgs {
  const MosqueAdminCampaignRouteArgs({this.key, required this.campaignId});

  final _i94.Key? key;

  final int campaignId;

  @override
  String toString() {
    return 'MosqueAdminCampaignRouteArgs{key: $key, campaignId: $campaignId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueAdminCampaignRouteArgs) return false;
    return key == other.key && campaignId == other.campaignId;
  }

  @override
  int get hashCode => key.hashCode ^ campaignId.hashCode;
}

/// generated route for
/// [_i37.MosqueAdminCampaignsPage]
class MosqueAdminCampaignsRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminCampaignsRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminCampaignsRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminCampaignsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i37.MosqueAdminCampaignsPage();
    },
  );
}

/// generated route for
/// [_i38.MosqueAdminCommunityPage]
class MosqueAdminCommunityRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminCommunityRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminCommunityRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminCommunityRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i38.MosqueAdminCommunityPage();
    },
  );
}

/// generated route for
/// [_i39.MosqueAdminCreatePostPage]
class MosqueAdminCreatePostRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminCreatePostRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminCreatePostRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminCreatePostRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i39.MosqueAdminCreatePostPage();
    },
  );
}

/// generated route for
/// [_i40.MosqueAdminDashboardPage]
class MosqueAdminDashboardRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminDashboardRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminDashboardRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminDashboardRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i40.MosqueAdminDashboardPage();
    },
  );
}

/// generated route for
/// [_i41.MosqueAdminDonorsPage]
class MosqueAdminDonorsRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminDonorsRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminDonorsRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminDonorsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i41.MosqueAdminDonorsPage();
    },
  );
}

/// generated route for
/// [_i42.MosqueAdminEditProfilePage]
class MosqueAdminEditProfileRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminEditProfileRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminEditProfileRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminEditProfileRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i42.MosqueAdminEditProfilePage();
    },
  );
}

/// generated route for
/// [_i43.MosqueAdminFundraisingSettingsPage]
class MosqueAdminFundraisingSettingsRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminFundraisingSettingsRoute({
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueAdminFundraisingSettingsRoute.name,
         initialChildren: children,
       );

  static const String name = 'MosqueAdminFundraisingSettingsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i43.MosqueAdminFundraisingSettingsPage();
    },
  );
}

/// generated route for
/// [_i44.MosqueAdminMosquePage]
class MosqueAdminMosqueRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminMosqueRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminMosqueRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminMosqueRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i44.MosqueAdminMosquePage();
    },
  );
}

/// generated route for
/// [_i45.MosqueAdminNotificationsPage]
class MosqueAdminNotificationsRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminNotificationsRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminNotificationsRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminNotificationsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i45.MosqueAdminNotificationsPage();
    },
  );
}

/// generated route for
/// [_i46.MosqueAdminPostFormPage]
class MosqueAdminPostFormRoute
    extends _i93.PageRouteInfo<MosqueAdminPostFormRouteArgs> {
  MosqueAdminPostFormRoute({
    _i94.Key? key,
    required String type,
    int? postId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueAdminPostFormRoute.name,
         args: MosqueAdminPostFormRouteArgs(
           key: key,
           type: type,
           postId: postId,
         ),
         rawPathParams: {'type': type},
         initialChildren: children,
       );

  static const String name = 'MosqueAdminPostFormRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<MosqueAdminPostFormRouteArgs>(
        orElse: () =>
            MosqueAdminPostFormRouteArgs(type: pathParams.getString('type')),
      );
      return _i46.MosqueAdminPostFormPage(
        key: args.key,
        type: args.type,
        postId: args.postId,
      );
    },
  );
}

class MosqueAdminPostFormRouteArgs {
  const MosqueAdminPostFormRouteArgs({
    this.key,
    required this.type,
    this.postId,
  });

  final _i94.Key? key;

  final String type;

  final int? postId;

  @override
  String toString() {
    return 'MosqueAdminPostFormRouteArgs{key: $key, type: $type, postId: $postId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueAdminPostFormRouteArgs) return false;
    return key == other.key && type == other.type && postId == other.postId;
  }

  @override
  int get hashCode => key.hashCode ^ type.hashCode ^ postId.hashCode;
}

/// generated route for
/// [_i47.MosqueAdminReceiptsPage]
class MosqueAdminReceiptsRoute
    extends _i93.PageRouteInfo<MosqueAdminReceiptsRouteArgs> {
  MosqueAdminReceiptsRoute({
    _i94.Key? key,
    bool mine = false,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueAdminReceiptsRoute.name,
         args: MosqueAdminReceiptsRouteArgs(key: key, mine: mine),
         rawQueryParams: {'mine': mine},
         initialChildren: children,
       );

  static const String name = 'MosqueAdminReceiptsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<MosqueAdminReceiptsRouteArgs>(
        orElse: () => MosqueAdminReceiptsRouteArgs(
          mine: queryParams.getBool('mine', false),
        ),
      );
      return _i47.MosqueAdminReceiptsPage(key: args.key, mine: args.mine);
    },
  );
}

class MosqueAdminReceiptsRouteArgs {
  const MosqueAdminReceiptsRouteArgs({this.key, this.mine = false});

  final _i94.Key? key;

  final bool mine;

  @override
  String toString() {
    return 'MosqueAdminReceiptsRouteArgs{key: $key, mine: $mine}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueAdminReceiptsRouteArgs) return false;
    return key == other.key && mine == other.mine;
  }

  @override
  int get hashCode => key.hashCode ^ mine.hashCode;
}

/// generated route for
/// [_i48.MosqueAdminSadaqaSettingsPage]
class MosqueAdminSadaqaSettingsRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminSadaqaSettingsRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminSadaqaSettingsRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminSadaqaSettingsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i48.MosqueAdminSadaqaSettingsPage();
    },
  );
}

/// generated route for
/// [_i49.MosqueAdminShellPage]
class MosqueAdminShellRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminShellRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminShellRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminShellRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i49.MosqueAdminShellPage();
    },
  );
}

/// generated route for
/// [_i50.MosqueAdminStripePage]
class MosqueAdminStripeRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminStripeRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminStripeRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminStripeRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i50.MosqueAdminStripePage();
    },
  );
}

/// generated route for
/// [_i51.MosqueAdminTaxSettingsPage]
class MosqueAdminTaxSettingsRoute extends _i93.PageRouteInfo<void> {
  const MosqueAdminTaxSettingsRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueAdminTaxSettingsRoute.name, initialChildren: children);

  static const String name = 'MosqueAdminTaxSettingsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i51.MosqueAdminTaxSettingsPage();
    },
  );
}

/// generated route for
/// [_i52.MosqueBecomeMemberPage]
class MosqueBecomeMemberRoute
    extends _i93.PageRouteInfo<MosqueBecomeMemberRouteArgs> {
  MosqueBecomeMemberRoute({
    _i94.Key? key,
    required int mosqueId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueBecomeMemberRoute.name,
         args: MosqueBecomeMemberRouteArgs(key: key, mosqueId: mosqueId),
         rawPathParams: {'id': mosqueId},
         initialChildren: children,
       );

  static const String name = 'MosqueBecomeMemberRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<MosqueBecomeMemberRouteArgs>(
        orElse: () =>
            MosqueBecomeMemberRouteArgs(mosqueId: pathParams.getInt('id')),
      );
      return _i52.MosqueBecomeMemberPage(
        key: args.key,
        mosqueId: args.mosqueId,
      );
    },
  );
}

class MosqueBecomeMemberRouteArgs {
  const MosqueBecomeMemberRouteArgs({this.key, required this.mosqueId});

  final _i94.Key? key;

  final int mosqueId;

  @override
  String toString() {
    return 'MosqueBecomeMemberRouteArgs{key: $key, mosqueId: $mosqueId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueBecomeMemberRouteArgs) return false;
    return key == other.key && mosqueId == other.mosqueId;
  }

  @override
  int get hashCode => key.hashCode ^ mosqueId.hashCode;
}

/// generated route for
/// [_i53.MosqueCampaignPage]
class MosqueCampaignRoute extends _i93.PageRouteInfo<MosqueCampaignRouteArgs> {
  MosqueCampaignRoute({
    _i94.Key? key,
    required int mosqueId,
    required int campaignId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueCampaignRoute.name,
         args: MosqueCampaignRouteArgs(
           key: key,
           mosqueId: mosqueId,
           campaignId: campaignId,
         ),
         rawPathParams: {'id': mosqueId, 'campaignId': campaignId},
         initialChildren: children,
       );

  static const String name = 'MosqueCampaignRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<MosqueCampaignRouteArgs>(
        orElse: () => MosqueCampaignRouteArgs(
          mosqueId: pathParams.getInt('id'),
          campaignId: pathParams.getInt('campaignId'),
        ),
      );
      return _i53.MosqueCampaignPage(
        key: args.key,
        mosqueId: args.mosqueId,
        campaignId: args.campaignId,
      );
    },
  );
}

class MosqueCampaignRouteArgs {
  const MosqueCampaignRouteArgs({
    this.key,
    required this.mosqueId,
    required this.campaignId,
  });

  final _i94.Key? key;

  final int mosqueId;

  final int campaignId;

  @override
  String toString() {
    return 'MosqueCampaignRouteArgs{key: $key, mosqueId: $mosqueId, campaignId: $campaignId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueCampaignRouteArgs) return false;
    return key == other.key &&
        mosqueId == other.mosqueId &&
        campaignId == other.campaignId;
  }

  @override
  int get hashCode => key.hashCode ^ mosqueId.hashCode ^ campaignId.hashCode;
}

/// generated route for
/// [_i54.MosqueCheckoutPage]
class MosqueCheckoutRoute extends _i93.PageRouteInfo<MosqueCheckoutRouteArgs> {
  MosqueCheckoutRoute({
    _i94.Key? key,
    required int mosqueId,
    double amount = 10,
    String frequency = 'oneTime',
    int? campaignId,
    int? membershipId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueCheckoutRoute.name,
         args: MosqueCheckoutRouteArgs(
           key: key,
           mosqueId: mosqueId,
           amount: amount,
           frequency: frequency,
           campaignId: campaignId,
           membershipId: membershipId,
         ),
         rawPathParams: {'id': mosqueId},
         rawQueryParams: {
           'amount': amount,
           'frequency': frequency,
           'campaignId': campaignId,
           'membershipId': membershipId,
         },
         initialChildren: children,
       );

  static const String name = 'MosqueCheckoutRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<MosqueCheckoutRouteArgs>(
        orElse: () => MosqueCheckoutRouteArgs(
          mosqueId: pathParams.getInt('id'),
          amount: queryParams.getDouble('amount', 10),
          frequency: queryParams.getString('frequency', 'oneTime'),
          campaignId: queryParams.optInt('campaignId'),
          membershipId: queryParams.optInt('membershipId'),
        ),
      );
      return _i54.MosqueCheckoutPage(
        key: args.key,
        mosqueId: args.mosqueId,
        amount: args.amount,
        frequency: args.frequency,
        campaignId: args.campaignId,
        membershipId: args.membershipId,
      );
    },
  );
}

class MosqueCheckoutRouteArgs {
  const MosqueCheckoutRouteArgs({
    this.key,
    required this.mosqueId,
    this.amount = 10,
    this.frequency = 'oneTime',
    this.campaignId,
    this.membershipId,
  });

  final _i94.Key? key;

  final int mosqueId;

  final double amount;

  final String frequency;

  final int? campaignId;

  final int? membershipId;

  @override
  String toString() {
    return 'MosqueCheckoutRouteArgs{key: $key, mosqueId: $mosqueId, amount: $amount, frequency: $frequency, campaignId: $campaignId, membershipId: $membershipId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueCheckoutRouteArgs) return false;
    return key == other.key &&
        mosqueId == other.mosqueId &&
        amount == other.amount &&
        frequency == other.frequency &&
        campaignId == other.campaignId &&
        membershipId == other.membershipId;
  }

  @override
  int get hashCode =>
      key.hashCode ^
      mosqueId.hashCode ^
      amount.hashCode ^
      frequency.hashCode ^
      campaignId.hashCode ^
      membershipId.hashCode;
}

/// generated route for
/// [_i55.MosqueOnboardingPage]
class MosqueOnboardingRoute extends _i93.PageRouteInfo<void> {
  const MosqueOnboardingRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueOnboardingRoute.name, initialChildren: children);

  static const String name = 'MosqueOnboardingRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i55.MosqueOnboardingPage();
    },
  );
}

/// generated route for
/// [_i56.MosqueProfilePage]
class MosqueProfileRoute extends _i93.PageRouteInfo<MosqueProfileRouteArgs> {
  MosqueProfileRoute({
    _i94.Key? key,
    required int mosqueId,
    String? tab,
    int? postId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueProfileRoute.name,
         args: MosqueProfileRouteArgs(
           key: key,
           mosqueId: mosqueId,
           tab: tab,
           postId: postId,
         ),
         rawPathParams: {'id': mosqueId},
         rawQueryParams: {'tab': tab, 'postId': postId},
         initialChildren: children,
       );

  static const String name = 'MosqueProfileRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<MosqueProfileRouteArgs>(
        orElse: () => MosqueProfileRouteArgs(
          mosqueId: pathParams.getInt('id'),
          tab: queryParams.optString('tab'),
          postId: queryParams.optInt('postId'),
        ),
      );
      return _i56.MosqueProfilePage(
        key: args.key,
        mosqueId: args.mosqueId,
        tab: args.tab,
        postId: args.postId,
      );
    },
  );
}

class MosqueProfileRouteArgs {
  const MosqueProfileRouteArgs({
    this.key,
    required this.mosqueId,
    this.tab,
    this.postId,
  });

  final _i94.Key? key;

  final int mosqueId;

  final String? tab;

  final int? postId;

  @override
  String toString() {
    return 'MosqueProfileRouteArgs{key: $key, mosqueId: $mosqueId, tab: $tab, postId: $postId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueProfileRouteArgs) return false;
    return key == other.key &&
        mosqueId == other.mosqueId &&
        tab == other.tab &&
        postId == other.postId;
  }

  @override
  int get hashCode =>
      key.hashCode ^ mosqueId.hashCode ^ tab.hashCode ^ postId.hashCode;
}

/// generated route for
/// [_i57.MosqueReviewPage]
class MosqueReviewRoute extends _i93.PageRouteInfo<void> {
  const MosqueReviewRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueReviewRoute.name, initialChildren: children);

  static const String name = 'MosqueReviewRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i57.MosqueReviewPage();
    },
  );
}

/// generated route for
/// [_i58.MosqueRewardPage]
class MosqueRewardRoute extends _i93.PageRouteInfo<MosqueRewardRouteArgs> {
  MosqueRewardRoute({
    _i94.Key? key,
    required int mosqueId,
    double amount = 0,
    String frequency = 'oneTime',
    int? campaignId,
    int? membershipId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         MosqueRewardRoute.name,
         args: MosqueRewardRouteArgs(
           key: key,
           mosqueId: mosqueId,
           amount: amount,
           frequency: frequency,
           campaignId: campaignId,
           membershipId: membershipId,
         ),
         rawPathParams: {'id': mosqueId},
         rawQueryParams: {
           'amount': amount,
           'frequency': frequency,
           'campaignId': campaignId,
           'membershipId': membershipId,
         },
         initialChildren: children,
       );

  static const String name = 'MosqueRewardRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final queryParams = data.queryParams;
      final args = data.argsAs<MosqueRewardRouteArgs>(
        orElse: () => MosqueRewardRouteArgs(
          mosqueId: pathParams.getInt('id'),
          amount: queryParams.getDouble('amount', 0),
          frequency: queryParams.getString('frequency', 'oneTime'),
          campaignId: queryParams.optInt('campaignId'),
          membershipId: queryParams.optInt('membershipId'),
        ),
      );
      return _i58.MosqueRewardPage(
        key: args.key,
        mosqueId: args.mosqueId,
        amount: args.amount,
        frequency: args.frequency,
        campaignId: args.campaignId,
        membershipId: args.membershipId,
      );
    },
  );
}

class MosqueRewardRouteArgs {
  const MosqueRewardRouteArgs({
    this.key,
    required this.mosqueId,
    this.amount = 0,
    this.frequency = 'oneTime',
    this.campaignId,
    this.membershipId,
  });

  final _i94.Key? key;

  final int mosqueId;

  final double amount;

  final String frequency;

  final int? campaignId;

  final int? membershipId;

  @override
  String toString() {
    return 'MosqueRewardRouteArgs{key: $key, mosqueId: $mosqueId, amount: $amount, frequency: $frequency, campaignId: $campaignId, membershipId: $membershipId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! MosqueRewardRouteArgs) return false;
    return key == other.key &&
        mosqueId == other.mosqueId &&
        amount == other.amount &&
        frequency == other.frequency &&
        campaignId == other.campaignId &&
        membershipId == other.membershipId;
  }

  @override
  int get hashCode =>
      key.hashCode ^
      mosqueId.hashCode ^
      amount.hashCode ^
      frequency.hashCode ^
      campaignId.hashCode ^
      membershipId.hashCode;
}

/// generated route for
/// [_i59.MosqueSearchPage]
class MosqueSearchRoute extends _i93.PageRouteInfo<void> {
  const MosqueSearchRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueSearchRoute.name, initialChildren: children);

  static const String name = 'MosqueSearchRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i59.MosqueSearchPage();
    },
  );
}

/// generated route for
/// [_i60.MosqueSettingsPage]
class MosqueSettingsRoute extends _i93.PageRouteInfo<void> {
  const MosqueSettingsRoute({List<_i93.PageRouteInfo>? children})
    : super(MosqueSettingsRoute.name, initialChildren: children);

  static const String name = 'MosqueSettingsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i60.MosqueSettingsPage();
    },
  );
}

/// generated route for
/// [_i61.MyDonationsPage]
class MyDonationsRoute extends _i93.PageRouteInfo<void> {
  const MyDonationsRoute({List<_i93.PageRouteInfo>? children})
    : super(MyDonationsRoute.name, initialChildren: children);

  static const String name = 'MyDonationsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i61.MyDonationsPage();
    },
  );
}

/// generated route for
/// [_i62.OnboardingPage]
class OnboardingRoute extends _i93.PageRouteInfo<void> {
  const OnboardingRoute({List<_i93.PageRouteInfo>? children})
    : super(OnboardingRoute.name, initialChildren: children);

  static const String name = 'OnboardingRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i62.OnboardingPage();
    },
  );
}

/// generated route for
/// [_i63.PaywallPage]
class PaywallRoute extends _i93.PageRouteInfo<PaywallRouteArgs> {
  PaywallRoute({
    _i94.Key? key,
    String? ctx,
    bool fromGate = false,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         PaywallRoute.name,
         args: PaywallRouteArgs(key: key, ctx: ctx, fromGate: fromGate),
         rawQueryParams: {'ctx': ctx, 'fromGate': fromGate},
         initialChildren: children,
       );

  static const String name = 'PaywallRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<PaywallRouteArgs>(
        orElse: () => PaywallRouteArgs(
          ctx: queryParams.optString('ctx'),
          fromGate: queryParams.getBool('fromGate', false),
        ),
      );
      return _i63.PaywallPage(
        key: args.key,
        ctx: args.ctx,
        fromGate: args.fromGate,
      );
    },
  );
}

class PaywallRouteArgs {
  const PaywallRouteArgs({this.key, this.ctx, this.fromGate = false});

  final _i94.Key? key;

  final String? ctx;

  final bool fromGate;

  @override
  String toString() {
    return 'PaywallRouteArgs{key: $key, ctx: $ctx, fromGate: $fromGate}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PaywallRouteArgs) return false;
    return key == other.key && ctx == other.ctx && fromGate == other.fromGate;
  }

  @override
  int get hashCode => key.hashCode ^ ctx.hashCode ^ fromGate.hashCode;
}

/// generated route for
/// [_i64.PrayerTimesPage]
class PrayerTimesRoute extends _i93.PageRouteInfo<void> {
  const PrayerTimesRoute({List<_i93.PageRouteInfo>? children})
    : super(PrayerTimesRoute.name, initialChildren: children);

  static const String name = 'PrayerTimesRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i64.PrayerTimesPage();
    },
  );
}

/// generated route for
/// [_i65.PremiumWelcomePage]
class PremiumWelcomeRoute extends _i93.PageRouteInfo<PremiumWelcomeRouteArgs> {
  PremiumWelcomeRoute({
    _i94.Key? key,
    String? plan,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         PremiumWelcomeRoute.name,
         args: PremiumWelcomeRouteArgs(key: key, plan: plan),
         rawQueryParams: {'plan': plan},
         initialChildren: children,
       );

  static const String name = 'PremiumWelcomeRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<PremiumWelcomeRouteArgs>(
        orElse: () =>
            PremiumWelcomeRouteArgs(plan: queryParams.optString('plan')),
      );
      return _i65.PremiumWelcomePage(key: args.key, plan: args.plan);
    },
  );
}

class PremiumWelcomeRouteArgs {
  const PremiumWelcomeRouteArgs({this.key, this.plan});

  final _i94.Key? key;

  final String? plan;

  @override
  String toString() {
    return 'PremiumWelcomeRouteArgs{key: $key, plan: $plan}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PremiumWelcomeRouteArgs) return false;
    return key == other.key && plan == other.plan;
  }

  @override
  int get hashCode => key.hashCode ^ plan.hashCode;
}

/// generated route for
/// [_i66.ProfilePage]
class ProfileRoute extends _i93.PageRouteInfo<void> {
  const ProfileRoute({List<_i93.PageRouteInfo>? children})
    : super(ProfileRoute.name, initialChildren: children);

  static const String name = 'ProfileRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i66.ProfilePage();
    },
  );
}

/// generated route for
/// [_i67.ProfileStatisticsPage]
class ProfileStatisticsRoute extends _i93.PageRouteInfo<void> {
  const ProfileStatisticsRoute({List<_i93.PageRouteInfo>? children})
    : super(ProfileStatisticsRoute.name, initialChildren: children);

  static const String name = 'ProfileStatisticsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i67.ProfileStatisticsPage();
    },
  );
}

/// generated route for
/// [_i68.ProfileTypePage]
class ProfileTypeRoute extends _i93.PageRouteInfo<void> {
  const ProfileTypeRoute({List<_i93.PageRouteInfo>? children})
    : super(ProfileTypeRoute.name, initialChildren: children);

  static const String name = 'ProfileTypeRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i68.ProfileTypePage();
    },
  );
}

/// generated route for
/// [_i69.PushSettingsPage]
class PushSettingsRoute extends _i93.PageRouteInfo<void> {
  const PushSettingsRoute({List<_i93.PageRouteInfo>? children})
    : super(PushSettingsRoute.name, initialChildren: children);

  static const String name = 'PushSettingsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i69.PushSettingsPage();
    },
  );
}

/// generated route for
/// [_i70.QiblaFinderPage]
class QiblaFinderRoute extends _i93.PageRouteInfo<void> {
  const QiblaFinderRoute({List<_i93.PageRouteInfo>? children})
    : super(QiblaFinderRoute.name, initialChildren: children);

  static const String name = 'QiblaFinderRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i70.QiblaFinderPage();
    },
  );
}

/// generated route for
/// [_i71.QuizHistoryGamePage]
class QuizHistoryGameRoute
    extends _i93.PageRouteInfo<QuizHistoryGameRouteArgs> {
  QuizHistoryGameRoute({
    _i94.Key? key,
    required _i97.QhAttempt attempt,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         QuizHistoryGameRoute.name,
         args: QuizHistoryGameRouteArgs(key: key, attempt: attempt),
         initialChildren: children,
       );

  static const String name = 'QuizHistoryGameRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final args = data.argsAs<QuizHistoryGameRouteArgs>();
      return _i71.QuizHistoryGamePage(key: args.key, attempt: args.attempt);
    },
  );
}

class QuizHistoryGameRouteArgs {
  const QuizHistoryGameRouteArgs({this.key, required this.attempt});

  final _i94.Key? key;

  final _i97.QhAttempt attempt;

  @override
  String toString() {
    return 'QuizHistoryGameRouteArgs{key: $key, attempt: $attempt}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! QuizHistoryGameRouteArgs) return false;
    return key == other.key && attempt == other.attempt;
  }

  @override
  int get hashCode => key.hashCode ^ attempt.hashCode;
}

/// generated route for
/// [_i72.QuizHistoryMapPage]
class QuizHistoryMapRoute extends _i93.PageRouteInfo<QuizHistoryMapRouteArgs> {
  QuizHistoryMapRoute({
    _i98.Key? key,
    required String universeId,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         QuizHistoryMapRoute.name,
         args: QuizHistoryMapRouteArgs(key: key, universeId: universeId),
         rawPathParams: {'universe': universeId},
         initialChildren: children,
       );

  static const String name = 'QuizHistoryMapRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<QuizHistoryMapRouteArgs>(
        orElse: () => QuizHistoryMapRouteArgs(
          universeId: pathParams.getString('universe'),
        ),
      );
      return _i72.QuizHistoryMapPage(
        key: args.key,
        universeId: args.universeId,
      );
    },
  );
}

class QuizHistoryMapRouteArgs {
  const QuizHistoryMapRouteArgs({this.key, required this.universeId});

  final _i98.Key? key;

  final String universeId;

  @override
  String toString() {
    return 'QuizHistoryMapRouteArgs{key: $key, universeId: $universeId}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! QuizHistoryMapRouteArgs) return false;
    return key == other.key && universeId == other.universeId;
  }

  @override
  int get hashCode => key.hashCode ^ universeId.hashCode;
}

/// generated route for
/// [_i73.QuizHistoryUniversesPage]
class QuizHistoryUniversesRoute extends _i93.PageRouteInfo<void> {
  const QuizHistoryUniversesRoute({List<_i93.PageRouteInfo>? children})
    : super(QuizHistoryUniversesRoute.name, initialChildren: children);

  static const String name = 'QuizHistoryUniversesRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i73.QuizHistoryUniversesPage();
    },
  );
}

/// generated route for
/// [_i74.QuizPage]
class QuizRoute extends _i93.PageRouteInfo<void> {
  const QuizRoute({List<_i93.PageRouteInfo>? children})
    : super(QuizRoute.name, initialChildren: children);

  static const String name = 'QuizRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i74.QuizPage();
    },
  );
}

/// generated route for
/// [_i75.QuranPlayerPage]
class QuranPlayerRoute extends _i93.PageRouteInfo<void> {
  const QuranPlayerRoute({List<_i93.PageRouteInfo>? children})
    : super(QuranPlayerRoute.name, initialChildren: children);

  static const String name = 'QuranPlayerRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i75.QuranPlayerPage();
    },
  );
}

/// generated route for
/// [_i76.RemindersPage]
class RemindersRoute extends _i93.PageRouteInfo<void> {
  const RemindersRoute({List<_i93.PageRouteInfo>? children})
    : super(RemindersRoute.name, initialChildren: children);

  static const String name = 'RemindersRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i76.RemindersPage();
    },
  );
}

/// generated route for
/// [_i77.RewardDailyDhikrPage]
class RewardDailyDhikrRoute
    extends _i93.PageRouteInfo<RewardDailyDhikrRouteArgs> {
  RewardDailyDhikrRoute({
    _i94.Key? key,
    int dhikrCompleted = 0,
    int ajrEarned = 0,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         RewardDailyDhikrRoute.name,
         args: RewardDailyDhikrRouteArgs(
           key: key,
           dhikrCompleted: dhikrCompleted,
           ajrEarned: ajrEarned,
         ),
         rawQueryParams: {
           'dhikrCompleted': dhikrCompleted,
           'ajrEarned': ajrEarned,
         },
         initialChildren: children,
       );

  static const String name = 'RewardDailyDhikrRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<RewardDailyDhikrRouteArgs>(
        orElse: () => RewardDailyDhikrRouteArgs(
          dhikrCompleted: queryParams.getInt('dhikrCompleted', 0),
          ajrEarned: queryParams.getInt('ajrEarned', 0),
        ),
      );
      return _i77.RewardDailyDhikrPage(
        key: args.key,
        dhikrCompleted: args.dhikrCompleted,
        ajrEarned: args.ajrEarned,
      );
    },
  );
}

class RewardDailyDhikrRouteArgs {
  const RewardDailyDhikrRouteArgs({
    this.key,
    this.dhikrCompleted = 0,
    this.ajrEarned = 0,
  });

  final _i94.Key? key;

  final int dhikrCompleted;

  final int ajrEarned;

  @override
  String toString() {
    return 'RewardDailyDhikrRouteArgs{key: $key, dhikrCompleted: $dhikrCompleted, ajrEarned: $ajrEarned}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! RewardDailyDhikrRouteArgs) return false;
    return key == other.key &&
        dhikrCompleted == other.dhikrCompleted &&
        ajrEarned == other.ajrEarned;
  }

  @override
  int get hashCode =>
      key.hashCode ^ dhikrCompleted.hashCode ^ ajrEarned.hashCode;
}

/// generated route for
/// [_i78.RewardStreakPage]
class RewardStreakRoute extends _i93.PageRouteInfo<RewardStreakRouteArgs> {
  RewardStreakRoute({
    _i94.Key? key,
    int streakDay = 1,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         RewardStreakRoute.name,
         args: RewardStreakRouteArgs(key: key, streakDay: streakDay),
         rawQueryParams: {'streakDay': streakDay},
         initialChildren: children,
       );

  static const String name = 'RewardStreakRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<RewardStreakRouteArgs>(
        orElse: () => RewardStreakRouteArgs(
          streakDay: queryParams.getInt('streakDay', 1),
        ),
      );
      return _i78.RewardStreakPage(key: args.key, streakDay: args.streakDay);
    },
  );
}

class RewardStreakRouteArgs {
  const RewardStreakRouteArgs({this.key, this.streakDay = 1});

  final _i94.Key? key;

  final int streakDay;

  @override
  String toString() {
    return 'RewardStreakRouteArgs{key: $key, streakDay: $streakDay}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! RewardStreakRouteArgs) return false;
    return key == other.key && streakDay == other.streakDay;
  }

  @override
  int get hashCode => key.hashCode ^ streakDay.hashCode;
}

/// generated route for
/// [_i79.RootPage]
class RootRoute extends _i93.PageRouteInfo<void> {
  const RootRoute({List<_i93.PageRouteInfo>? children})
    : super(RootRoute.name, initialChildren: children);

  static const String name = 'RootRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i79.RootPage();
    },
  );
}

/// generated route for
/// [_i80.SettingsPage]
class SettingsRoute extends _i93.PageRouteInfo<void> {
  const SettingsRoute({List<_i93.PageRouteInfo>? children})
    : super(SettingsRoute.name, initialChildren: children);

  static const String name = 'SettingsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i80.SettingsPage();
    },
  );
}

/// generated route for
/// [_i81.SignInPage]
class SignInRoute extends _i93.PageRouteInfo<SignInRouteArgs> {
  SignInRoute({
    _i94.Key? key,
    _i99.SignInReason reason = _i99.SignInReason.generic,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         SignInRoute.name,
         args: SignInRouteArgs(key: key, reason: reason),
         initialChildren: children,
       );

  static const String name = 'SignInRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final args = data.argsAs<SignInRouteArgs>(
        orElse: () => const SignInRouteArgs(),
      );
      return _i81.SignInPage(key: args.key, reason: args.reason);
    },
  );
}

class SignInRouteArgs {
  const SignInRouteArgs({this.key, this.reason = _i99.SignInReason.generic});

  final _i94.Key? key;

  final _i99.SignInReason reason;

  @override
  String toString() {
    return 'SignInRouteArgs{key: $key, reason: $reason}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! SignInRouteArgs) return false;
    return key == other.key && reason == other.reason;
  }

  @override
  int get hashCode => key.hashCode ^ reason.hashCode;
}

/// generated route for
/// [_i82.SignUpPage]
class SignUpRoute extends _i93.PageRouteInfo<void> {
  const SignUpRoute({List<_i93.PageRouteInfo>? children})
    : super(SignUpRoute.name, initialChildren: children);

  static const String name = 'SignUpRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i82.SignUpPage();
    },
  );
}

/// generated route for
/// [_i83.SourcePage]
class SourceRoute extends _i93.PageRouteInfo<void> {
  const SourceRoute({List<_i93.PageRouteInfo>? children})
    : super(SourceRoute.name, initialChildren: children);

  static const String name = 'SourceRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i83.SourcePage();
    },
  );
}

/// generated route for
/// [_i84.SourceRouterPage]
class SourceRouterRoute extends _i93.PageRouteInfo<void> {
  const SourceRouterRoute({List<_i93.PageRouteInfo>? children})
    : super(SourceRouterRoute.name, initialChildren: children);

  static const String name = 'SourceRouterRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i84.SourceRouterPage();
    },
  );
}

/// generated route for
/// [_i85.SurahDetailPage]
class SurahDetailRoute extends _i93.PageRouteInfo<SurahDetailRouteArgs> {
  SurahDetailRoute({
    _i94.Key? key,
    required int surahNumber,
    List<_i93.PageRouteInfo>? children,
  }) : super(
         SurahDetailRoute.name,
         args: SurahDetailRouteArgs(key: key, surahNumber: surahNumber),
         rawPathParams: {'surahId': surahNumber},
         initialChildren: children,
       );

  static const String name = 'SurahDetailRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final pathParams = data.inheritedPathParams;
      final args = data.argsAs<SurahDetailRouteArgs>(
        orElse: () =>
            SurahDetailRouteArgs(surahNumber: pathParams.getInt('surahId')),
      );
      return _i85.SurahDetailPage(key: args.key, surahNumber: args.surahNumber);
    },
  );
}

class SurahDetailRouteArgs {
  const SurahDetailRouteArgs({this.key, required this.surahNumber});

  final _i94.Key? key;

  final int surahNumber;

  @override
  String toString() {
    return 'SurahDetailRouteArgs{key: $key, surahNumber: $surahNumber}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! SurahDetailRouteArgs) return false;
    return key == other.key && surahNumber == other.surahNumber;
  }

  @override
  int get hashCode => key.hashCode ^ surahNumber.hashCode;
}

/// generated route for
/// [_i86.ToolsPage]
class ToolsRoute extends _i93.PageRouteInfo<void> {
  const ToolsRoute({List<_i93.PageRouteInfo>? children})
    : super(ToolsRoute.name, initialChildren: children);

  static const String name = 'ToolsRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i86.ToolsPage();
    },
  );
}

/// generated route for
/// [_i87.ToolsRouterPage]
class ToolsRouterRoute extends _i93.PageRouteInfo<void> {
  const ToolsRouterRoute({List<_i93.PageRouteInfo>? children})
    : super(ToolsRouterRoute.name, initialChildren: children);

  static const String name = 'ToolsRouterRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i87.ToolsRouterPage();
    },
  );
}

/// generated route for
/// [_i88.WebViewPage]
class WebViewRoute extends _i93.PageRouteInfo<WebViewRouteArgs> {
  WebViewRoute({
    _i94.Key? key,
    String url = '',
    String title = '',
    List<_i93.PageRouteInfo>? children,
  }) : super(
         WebViewRoute.name,
         args: WebViewRouteArgs(key: key, url: url, title: title),
         rawQueryParams: {'url': url, 'title': title},
         initialChildren: children,
       );

  static const String name = 'WebViewRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      final queryParams = data.queryParams;
      final args = data.argsAs<WebViewRouteArgs>(
        orElse: () => WebViewRouteArgs(
          url: queryParams.getString('url', ''),
          title: queryParams.getString('title', ''),
        ),
      );
      return _i88.WebViewPage(key: args.key, url: args.url, title: args.title);
    },
  );
}

class WebViewRouteArgs {
  const WebViewRouteArgs({this.key, this.url = '', this.title = ''});

  final _i94.Key? key;

  final String url;

  final String title;

  @override
  String toString() {
    return 'WebViewRouteArgs{key: $key, url: $url, title: $title}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! WebViewRouteArgs) return false;
    return key == other.key && url == other.url && title == other.title;
  }

  @override
  int get hashCode => key.hashCode ^ url.hashCode ^ title.hashCode;
}

/// generated route for
/// [_i89.WelcomePage]
class WelcomeRoute extends _i93.PageRouteInfo<void> {
  const WelcomeRoute({List<_i93.PageRouteInfo>? children})
    : super(WelcomeRoute.name, initialChildren: children);

  static const String name = 'WelcomeRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i89.WelcomePage();
    },
  );
}

/// generated route for
/// [_i90.ZakatCalculatorPage]
class ZakatCalculatorRoute extends _i93.PageRouteInfo<void> {
  const ZakatCalculatorRoute({List<_i93.PageRouteInfo>? children})
    : super(ZakatCalculatorRoute.name, initialChildren: children);

  static const String name = 'ZakatCalculatorRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i90.ZakatCalculatorPage();
    },
  );
}

/// generated route for
/// [_i91.ZakatCheckoutPage]
class ZakatCheckoutRoute extends _i93.PageRouteInfo<void> {
  const ZakatCheckoutRoute({List<_i93.PageRouteInfo>? children})
    : super(ZakatCheckoutRoute.name, initialChildren: children);

  static const String name = 'ZakatCheckoutRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i91.ZakatCheckoutPage();
    },
  );
}

/// generated route for
/// [_i92.ZakatRewardPage]
class ZakatRewardRoute extends _i93.PageRouteInfo<void> {
  const ZakatRewardRoute({List<_i93.PageRouteInfo>? children})
    : super(ZakatRewardRoute.name, initialChildren: children);

  static const String name = 'ZakatRewardRoute';

  static _i93.PageInfo page = _i93.PageInfo(
    name,
    builder: (data) {
      return const _i92.ZakatRewardPage();
    },
  );
}

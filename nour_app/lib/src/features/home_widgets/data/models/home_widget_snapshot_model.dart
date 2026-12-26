import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// Where a prayer time comes from.
enum WidgetPrayerSource { computed, mosque }

/// What a Premium-size widget shows once `accessUntil` has passed.
enum WidgetExpiryView { locked, refresh }

/// One prayer of the 30-day schedule read by the native widgets.
class WidgetPrayerModel extends Equatable {
  const WidgetPrayerModel({
    required this.slot,
    required this.name,
    required this.at,
    required this.label,
    required this.iqama,
    required this.utcOffsetMin,
    required this.source,
  });

  final PrayerSlot slot;

  /// Localized prayer name.
  final String name;

  /// Absolute instant, epoch milliseconds.
  final int at;

  /// `HH:mm` as displayed in the app (wall clock of the mosque for its times).
  final String label;

  /// Minutes shown as "+N" (0 = hidden).
  final int iqama;

  /// UTC offset at [at] in the timezone used to build [label].
  final int utcOffsetMin;
  final WidgetPrayerSource source;

  WidgetPrayerModel withName(String name) => WidgetPrayerModel(
        slot: slot,
        name: name,
        at: at,
        label: label,
        iqama: iqama,
        utcOffsetMin: utcOffsetMin,
        source: source,
      );

  static WidgetPrayerModel? fromJson(Json json) {
    final slot = PrayerSlot.values.asNameMap()[json['slot']];
    final source = WidgetPrayerSource.values.asNameMap()[json['source']];
    final at = json['at'];
    final label = json['label'];
    if (slot == null || source == null || at is! int || label is! String) return null;
    return WidgetPrayerModel(
      slot: slot,
      name: json['name'] as String? ?? '',
      at: at,
      label: label,
      iqama: (json['iqama'] as num?)?.toInt() ?? 0,
      utcOffsetMin: (json['utcOffsetMin'] as num?)?.toInt() ?? 0,
      source: source,
    );
  }

  Json toJson() => {
        'slot': slot.name,
        'name': name,
        'at': at,
        'label': label,
        'iqama': iqama,
        'utcOffsetMin': utcOffsetMin,
        'source': source.name,
      };

  @override
  List<Object?> get props => [slot, name, at, label, iqama, utcOffsetMin, source];
}

/// Premium status reduced to a date rule: native code only compares dates.
class WidgetPremiumModel extends Equatable {
  const WidgetPremiumModel({required this.active, required this.accessUntil, required this.onExpiry});

  static const inactive = WidgetPremiumModel(active: false, accessUntil: null, onExpiry: WidgetExpiryView.locked);

  final bool active;

  /// Epoch milliseconds, null = no end date.
  final int? accessUntil;
  final WidgetExpiryView onExpiry;

  static WidgetPremiumModel? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return WidgetPremiumModel(
      active: raw['active'] == true,
      accessUntil: (raw['accessUntil'] as num?)?.toInt(),
      onExpiry: WidgetExpiryView.values.asNameMap()[raw['onExpiry']] ?? WidgetExpiryView.refresh,
    );
  }

  Json toJson() => {'active': active, 'accessUntil': accessUntil, 'onExpiry': onExpiry.name};

  @override
  List<Object?> get props => [active, accessUntil, onExpiry];
}

/// Fixed texts drawn by the widgets, already in the app language.
class WidgetStringsModel extends Equatable {
  const WidgetStringsModel({
    required this.nextPrayer,
    required this.unlockTitle,
    required this.unlockCta,
    required this.refreshTitle,
    required this.refreshCta,
  });

  final String nextPrayer;
  final String unlockTitle;
  final String unlockCta;
  final String refreshTitle;
  final String refreshCta;

  factory WidgetStringsModel.fromJson(Json json) => WidgetStringsModel(
        nextPrayer: json['nextPrayer'] as String? ?? '',
        unlockTitle: json['unlockTitle'] as String? ?? '',
        unlockCta: json['unlockCta'] as String? ?? '',
        refreshTitle: json['refreshTitle'] as String? ?? '',
        refreshCta: json['refreshCta'] as String? ?? '',
      );

  Json toJson() => {
        'nextPrayer': nextPrayer,
        'unlockTitle': unlockTitle,
        'unlockCta': unlockCta,
        'refreshTitle': refreshTitle,
        'refreshCta': refreshCta,
      };

  @override
  List<Object?> get props => [nextPrayer, unlockTitle, unlockCta, refreshTitle, refreshCta];
}

/// The single JSON document shared with the native widgets
/// (docs/HOME_WIDGETS_IMPLEMENTATION.md §4.2).
///
/// Never add a user id, email, coordinates, token, plan, price or family
/// information here: other processes on the device read this document.
class HomeWidgetSnapshotModel extends Equatable {
  const HomeWidgetSnapshotModel({
    required this.generatedAt,
    required this.locale,
    required this.rtl,
    required this.strings,
    required this.premium,
    required this.prayers,
  });

  /// Schema version. Native code treats any other value as "needs refresh".
  static const version = 1;

  final DateTime generatedAt;
  final String locale;
  final bool rtl;
  final WidgetStringsModel strings;

  /// Null until the server answered at least once.
  final WidgetPremiumModel? premium;

  /// Sorted by [WidgetPrayerModel.at].
  final List<WidgetPrayerModel> prayers;

  static HomeWidgetSnapshotModel? fromJson(Json json) {
    final generatedAt = json['generatedAt'];
    if (json['v'] != version || generatedAt is! int) return null;
    return HomeWidgetSnapshotModel(
      generatedAt: DateTime.fromMillisecondsSinceEpoch(generatedAt),
      locale: json['locale'] as String? ?? 'en',
      rtl: json['rtl'] == true,
      strings: WidgetStringsModel.fromJson((json['strings'] as Map? ?? const {}).cast<String, dynamic>()),
      premium: WidgetPremiumModel.fromJson(json['premium']),
      prayers: [
        for (final row in json['prayers'] as List? ?? const [])
          if (row is Map) ?WidgetPrayerModel.fromJson(row.cast<String, dynamic>()),
      ],
    );
  }

  Json toJson() => {
        'v': version,
        'generatedAt': generatedAt.millisecondsSinceEpoch,
        'locale': locale,
        'rtl': rtl,
        'strings': strings.toJson(),
        if (premium != null) 'premium': premium!.toJson(),
        'prayers': [for (final p in prayers) p.toJson()],
      };

  /// Same content, ignoring [generatedAt].
  bool sameContentAs(HomeWidgetSnapshotModel other) =>
      other.locale == locale &&
      other.rtl == rtl &&
      other.strings == strings &&
      other.premium == premium &&
      _sameRows(other.prayers);

  bool _sameRows(List<WidgetPrayerModel> other) {
    if (other.length != prayers.length) return false;
    for (var i = 0; i < prayers.length; i++) {
      if (other[i] != prayers[i]) return false;
    }
    return true;
  }

  @override
  List<Object?> get props => [generatedAt, locale, rtl, strings, premium, prayers];
}

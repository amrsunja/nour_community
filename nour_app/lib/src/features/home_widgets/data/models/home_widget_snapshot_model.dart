import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import '../../domain/home_widget_kind.dart';
import 'home_widget_sections_model.dart';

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
    this.date,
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

  /// `YYYY-MM-DD` of the schedule day, linking the row to its
  /// [WidgetDayModel]. Isha after midnight keeps the date of its day. Null in
  /// documents written before the Premium widgets.
  final String? date;

  WidgetPrayerModel withName(String name) => WidgetPrayerModel(
        slot: slot,
        name: name,
        at: at,
        label: label,
        iqama: iqama,
        utcOffsetMin: utcOffsetMin,
        source: source,
        date: date,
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
      date: json['date'] as String?,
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
        if (date != null) 'date': date,
      };

  @override
  List<Object?> get props => [slot, name, at, label, iqama, utcOffsetMin, source, date];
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

/// Fixed texts drawn (or spoken) by the widgets. The names are the JSON keys.
enum WidgetText {
  nextPrayer,
  sunrise,
  jumua,
  ayahTitle,
  readAyah,
  tasbihTitle,
  streakTitle,
  weekTitle,
  mashallah,
  relight,
  unlockTitle,
  unlockCta,
  refreshTitle,
  refreshOtherTitle,
  refreshCta,
  // Screen readers only.
  addOne,
  nextDhikr,
  playAyah,
  pauseAyah,
  audioUnavailable,
  showTranslation,
  showTransliteration,
  dayDone,
  dayMissed,
  dayToday,
  dayUpcoming,
}

/// Texts already in the app language. A missing one falls back to the native
/// string of the same purpose.
class WidgetStringsModel extends Equatable {
  const WidgetStringsModel(this.texts, {this.dayLetters = const [], this.dayNames = const []});

  final Map<WidgetText, String> texts;

  /// Monday → Sunday, one letter and full name.
  final List<String> dayLetters;
  final List<String> dayNames;

  static List<String> _list(Object? raw) => [for (final e in raw as List? ?? const []) e.toString()];

  factory WidgetStringsModel.fromJson(Json json) => WidgetStringsModel(
        {
          for (final t in WidgetText.values)
            if (json[t.name] is String) t: json[t.name] as String,
        },
        dayLetters: _list(json['dayLetters']),
        dayNames: _list(json['dayNames']),
      );

  Json toJson() => {
        for (final t in texts.entries) t.key.name: t.value,
        if (dayLetters.isNotEmpty) 'dayLetters': dayLetters,
        if (dayNames.isNotEmpty) 'dayNames': dayNames,
      };

  @override
  List<Object?> get props => [texts, dayLetters, dayNames];
}

/// The single JSON document shared with the native widgets
/// (docs/HOME_WIDGETS_IMPLEMENTATION.md §4.2).
///
/// Never add a user id, email, coordinates, token, plan, price or family
/// information here: other processes on the device read this document. The
/// mosque (it reveals a religion and a place) and the user's progress are
/// written only while Premium is active.
class HomeWidgetSnapshotModel extends Equatable {
  const HomeWidgetSnapshotModel({
    required this.generatedAt,
    required this.locale,
    required this.rtl,
    required this.strings,
    required this.premium,
    required this.prayers,
    this.mosque,
    this.days = const [],
    this.ayahs = const [],
    this.tasbih,
    this.streak,
  });

  /// Schema version. Native code treats any other value as "needs refresh".
  /// Stays at 1 for additions: after an app update the native code reads the
  /// old document until Nour is opened, and new sections are optional.
  static const version = 1;

  final DateTime generatedAt;
  final String locale;
  final bool rtl;
  final WidgetStringsModel strings;

  /// Null until the server answered at least once.
  final WidgetPremiumModel? premium;

  /// Sorted by [WidgetPrayerModel.at].
  final List<WidgetPrayerModel> prayers;

  // Premium sections. Empty / null unless Premium is active.
  final WidgetMosqueModel? mosque;
  final List<WidgetDayModel> days;
  final List<WidgetAyahModel> ayahs;
  final WidgetTasbihModel? tasbih;
  final WidgetStreakModel? streak;

  HomeWidgetSnapshotModel withTasbih(WidgetTasbihModel value) => HomeWidgetSnapshotModel(
        generatedAt: generatedAt,
        locale: locale,
        rtl: rtl,
        strings: strings,
        premium: premium,
        prayers: prayers,
        mosque: mosque,
        days: days,
        ayahs: ayahs,
        tasbih: value,
        streak: streak,
      );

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
        for (final row in _rows(json['prayers'])) ?WidgetPrayerModel.fromJson(row),
      ],
      mosque: WidgetMosqueModel.fromJson(json['mosque']),
      days: [
        for (final row in _rows(json['days'])) ?WidgetDayModel.fromJson(row),
      ],
      ayahs: [
        for (final row in _rows(json['ayahs'])) ?WidgetAyahModel.fromJson(row),
      ],
      tasbih: WidgetTasbihModel.fromJson(json['tasbih']),
      streak: WidgetStreakModel.fromJson(json['streak']),
    );
  }

  /// Maps of a list; anything unreadable is skipped, not thrown.
  static Iterable<Json> _rows(Object? raw) =>
      raw is List ? raw.whereType<Map>().map((m) => m.cast<String, dynamic>()) : const [];

  Json toJson() => {
        'v': version,
        'generatedAt': generatedAt.millisecondsSinceEpoch,
        'locale': locale,
        'rtl': rtl,
        'strings': strings.toJson(),
        if (premium != null) 'premium': premium!.toJson(),
        'prayers': [for (final p in prayers) p.toJson()],
        if (mosque != null) 'mosque': mosque!.toJson(),
        if (days.isNotEmpty) 'days': [for (final d in days) d.toJson()],
        if (ayahs.isNotEmpty) 'ayahs': [for (final a in ayahs) a.toJson()],
        if (tasbih != null) 'tasbih': tasbih!.toJson(),
        if (streak != null) 'streak': streak!.toJson(),
      };

  /// Same content, ignoring [generatedAt].
  bool sameContentAs(HomeWidgetSnapshotModel other) => changedKinds(other).isEmpty;

  /// Widgets that would draw something else with [other].
  Set<HomeWidgetKind> changedKinds(HomeWidgetSnapshotModel other) {
    if (_common != other._common) return HomeWidgetKind.values.toSet();
    return {
      for (final kind in HomeWidgetKind.values)
        if (_sectionsOf(kind) != other._sectionsOf(kind)) kind,
    };
  }

  /// Read by every widget.
  _Sections get _common => _Sections([locale, rtl, strings, premium]);

  _Sections _sectionsOf(HomeWidgetKind kind) => _Sections(switch (kind) {
        HomeWidgetKind.prayer => [prayers, mosque, days],
        HomeWidgetKind.ayah => [ayahs],
        HomeWidgetKind.tasbih => [tasbih],
        HomeWidgetKind.streak => [streak],
      });

  @override
  List<Object?> get props =>
      [generatedAt, locale, rtl, strings, premium, prayers, mosque, days, ayahs, tasbih, streak];
}

/// Deep equality over a few sections.
class _Sections extends Equatable {
  const _Sections(this.props);

  @override
  final List<Object?> props;
}

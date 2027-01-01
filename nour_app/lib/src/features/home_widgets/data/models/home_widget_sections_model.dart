import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// Optional sections of the snapshot, one per Premium widget
/// (docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §4.2). A missing or unreadable
/// section only affects the widgets that need it.

/// `YYYY-MM-DD`: calendar dates cross to native code as text, never as an
/// instant, so a timezone can't move them.
String widgetDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Principal mosque shown by the large prayer widget.
class WidgetMosqueModel extends Equatable {
  const WidgetMosqueModel({required this.name, this.logoFile});

  final String name;

  /// File name inside the shared widget folder; null = placeholder.
  final String? logoFile;

  static WidgetMosqueModel? fromJson(Object? raw) {
    if (raw is! Map || raw['name'] is! String) return null;
    return WidgetMosqueModel(name: raw['name'] as String, logoFile: raw['logoFile'] as String?);
  }

  Json toJson() => {'name': name, 'logoFile': logoFile};

  @override
  List<Object?> get props => [name, logoFile];
}

/// What the prayer widgets show about a whole day.
class WidgetDayModel extends Equatable {
  const WidgetDayModel({required this.date, required this.dateLabel, this.sunrise, this.jumua});

  final String date;

  /// "Sun, 18 Safar".
  final String dateLabel;

  /// `HH:mm`, null = unknown (hidden).
  final String? sunrise;

  /// `HH:mm` of the coming Friday, null = unknown (hidden).
  final String? jumua;

  static WidgetDayModel? fromJson(Json json) {
    final date = json['date'];
    if (date is! String) return null;
    return WidgetDayModel(
      date: date,
      dateLabel: json['dateLabel'] as String? ?? '',
      sunrise: json['sunrise'] as String?,
      jumua: json['jumua'] as String?,
    );
  }

  Json toJson() => {'date': date, 'dateLabel': dateLabel, 'sunrise': sunrise, 'jumua': jumua};

  @override
  List<Object?> get props => [date, dateLabel, sunrise, jumua];
}

/// Verse of one UTC day.
class WidgetAyahModel extends Equatable {
  const WidgetAyahModel({
    required this.day,
    required this.surah,
    required this.ayah,
    required this.reference,
    required this.arabic,
    this.translation,
    this.transliteration,
    this.audioUrl,
  });

  /// Whole UTC days since 1970-01-01.
  final int day;
  final int surah;
  final int ayah;
  final String reference;
  final String arabic;

  /// Null in Arabic.
  final String? translation;

  /// Null when not downloaded yet, or in Arabic.
  final String? transliteration;
  final String? audioUrl;

  WidgetAyahModel withTransliteration(String? value) => WidgetAyahModel(
        day: day,
        surah: surah,
        ayah: ayah,
        reference: reference,
        arabic: arabic,
        translation: translation,
        transliteration: value,
        audioUrl: audioUrl,
      );

  static WidgetAyahModel? fromJson(Json json) {
    final day = json['day'], surah = json['surah'], ayah = json['ayah'], arabic = json['arabic'];
    if (day is! int || surah is! int || ayah is! int || arabic is! String) return null;
    return WidgetAyahModel(
      day: day,
      surah: surah,
      ayah: ayah,
      reference: json['reference'] as String? ?? '$surah:$ayah',
      arabic: arabic,
      translation: json['translation'] as String?,
      transliteration: json['transliteration'] as String?,
      audioUrl: json['audioUrl'] as String?,
    );
  }

  Json toJson() => {
        'day': day,
        'surah': surah,
        'ayah': ayah,
        'reference': reference,
        'arabic': arabic,
        'translation': translation,
        'transliteration': transliteration,
        'audioUrl': audioUrl,
      };

  @override
  List<Object?> get props => [day, surah, ayah, reference, arabic, translation, transliteration, audioUrl];
}

class WidgetTasbihItemModel extends Equatable {
  const WidgetTasbihItemModel({
    required this.id,
    required this.arabic,
    required this.name,
    required this.target,
    required this.ofLabel,
    required this.count,
  });

  final int id;
  final String arabic;
  final String name;
  final int target;

  /// "of 33".
  final String ofLabel;

  /// Count known by the server for [WidgetTasbihModel.date]. Taps made in the
  /// widget are kept by native code and added on top.
  final int count;

  WidgetTasbihItemModel withCount(int value) =>
      WidgetTasbihItemModel(id: id, arabic: arabic, name: name, target: target, ofLabel: ofLabel, count: value);

  static WidgetTasbihItemModel? fromJson(Json json) {
    final id = json['id'], target = json['target'], arabic = json['arabic'];
    if (id is! int || target is! int || target <= 0 || arabic is! String) return null;
    return WidgetTasbihItemModel(
      id: id,
      arabic: arabic,
      name: json['name'] as String? ?? '',
      target: target,
      ofLabel: json['ofLabel'] as String? ?? '/ $target',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  Json toJson() => {'id': id, 'arabic': arabic, 'name': name, 'target': target, 'ofLabel': ofLabel, 'count': count};

  @override
  List<Object?> get props => [id, arabic, name, target, ofLabel, count];
}

class WidgetTasbihModel extends Equatable {
  const WidgetTasbihModel({
    required this.date,
    required this.session,
    required this.items,
    this.appliedBatches = const [],
  });

  /// Local date the counts belong to. On any other date they are ignored.
  final String date;

  /// Random local id of the signed-in session. Native code stamps every tap
  /// with it, so one account's taps are never sent to another.
  final String session;
  final List<WidgetTasbihItemModel> items;

  /// Batches already included in the counts: native code must not add them.
  final List<String> appliedBatches;

  WidgetTasbihModel withApplied(List<String> ids) =>
      WidgetTasbihModel(date: date, session: session, items: items, appliedBatches: ids);

  /// The server accepted [batchId] and now holds [count] for [dhikrId] on
  /// [day]: both change in one document, so a tap is never seen twice or lost.
  WidgetTasbihModel withServerCount({
    required String batchId,
    required int dhikrId,
    required String day,
    required int count,
  }) {
    final applied = [...appliedBatches.where((id) => id != batchId), batchId];
    // Yesterday's taps don't change what is shown today.
    if (day.compareTo(date) < 0) return withApplied(applied);
    final newDay = day != date;
    return WidgetTasbihModel(
      date: day,
      session: session,
      items: [
        for (final item in items)
          if (item.id == dhikrId) item.withCount(count) else newDay ? item.withCount(0) : item,
      ],
      appliedBatches: applied,
    );
  }

  static WidgetTasbihModel? fromJson(Object? raw) {
    if (raw is! Map || raw['date'] is! String || raw['session'] is! String) return null;
    return WidgetTasbihModel(
      date: raw['date'] as String,
      session: raw['session'] as String,
      items: [
        for (final row in raw['items'] as List? ?? const [])
          if (row is Map) ?WidgetTasbihItemModel.fromJson(row.cast<String, dynamic>()),
      ],
      appliedBatches: [for (final id in raw['appliedBatches'] as List? ?? const []) id.toString()],
    );
  }

  Json toJson() => {
        'date': date,
        'session': session,
        'items': [for (final i in items) i.toJson()],
        'appliedBatches': appliedBatches,
      };

  @override
  List<Object?> get props => [date, session, items, appliedBatches];
}

class WidgetStreakModel extends Equatable {
  const WidgetStreakModel({
    required this.days,
    required this.lastCounted,
    this.completed = const [],
    required this.label,
    required this.labelZero,
  });

  /// Length of the run ending at [lastCounted]. Native code shows 0 by itself
  /// once [lastCounted] is older than yesterday.
  final int days;
  final String? lastCounted;

  /// Completed days of the current week, sorted: those outside the run too.
  final List<String> completed;

  /// "Streak days" in the plural form of [days], and of 0.
  final String label;
  final String labelZero;

  static WidgetStreakModel? fromJson(Object? raw) {
    if (raw is! Map || raw['days'] is! int) return null;
    return WidgetStreakModel(
      days: raw['days'] as int,
      lastCounted: raw['lastCounted'] as String?,
      completed: [
        if (raw['completed'] case final List days) ...days.whereType<String>(),
      ],
      label: raw['label'] as String? ?? '',
      labelZero: raw['labelZero'] as String? ?? '',
    );
  }

  Json toJson() => {
        'days': days,
        'lastCounted': lastCounted,
        'completed': completed,
        'label': label,
        'labelZero': labelZero,
      };

  @override
  List<Object?> get props => [days, lastCounted, completed, label, labelZero];
}

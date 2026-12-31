import 'package:nour/src/features/dhikr/data/models/dhikr_model.dart';

import '../data/models/home_widget_sections_model.dart';

/// Dhikrs offered by the widget: the first ones by id, the same every day.
const widgetTasbihDhikrs = 4;

/// Counts of the day per dhikr id, or null when they could not be loaded:
/// 0 is then never written over a known count.
typedef DhikrCounts = Map<int, int>;

/// [previous] is returned unchanged while the dhikrs themselves are unknown.
WidgetTasbihModel? buildTasbihSection({
  required List<DhikrModel> dhikrs,
  required DhikrCounts? counts,
  required String today,
  required String session,
  required String langCode,
  required String Function(int target) ofLabel,
  required WidgetTasbihModel? previous,
}) {
  if (dhikrs.isEmpty) return previous?.session == session ? previous : null;
  final sameSession = previous != null && previous.session == session;
  final kept = {
    if (sameSession && previous.date == today)
      for (final item in previous.items) item.id: item.count,
  };
  final active = dhikrs.where((d) => d.isActive && d.minCount > 0).toList()..sort((a, b) => a.id.compareTo(b.id));

  return WidgetTasbihModel(
    date: today,
    session: session,
    items: [
      for (final d in active.take(widgetTasbihDhikrs))
        WidgetTasbihItemModel(
          id: d.id,
          arabic: d.arabicText,
          name: d.transcription(langCode),
          target: d.minCount,
          ofLabel: ofLabel(d.minCount),
          count: (counts == null ? kept[d.id] : counts[d.id]) ?? 0,
        ),
    ],
    appliedBatches: sameSession ? previous.appliedBatches : const [],
  );
}

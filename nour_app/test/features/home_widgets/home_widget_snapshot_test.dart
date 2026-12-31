import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_snapshot_model.dart';

const _strings = WidgetStringsModel({
  WidgetText.nextPrayer: 'Next prayer',
  WidgetText.unlockTitle: 'Prayer times at a glance',
  WidgetText.unlockCta: 'Unlock with Premium',
  WidgetText.refreshTitle: 'Your prayer times need a refresh',
  WidgetText.refreshCta: 'Open Nour',
});

HomeWidgetSnapshotModel _snapshot({int generatedAt = 1798278000000, WidgetPremiumModel? premium}) =>
    HomeWidgetSnapshotModel(
      generatedAt: DateTime.fromMillisecondsSinceEpoch(generatedAt),
      locale: 'en',
      rtl: false,
      strings: _strings,
      premium: premium,
      prayers: const [
        WidgetPrayerModel(
          slot: PrayerSlot.maghrib,
          name: 'Maghrib',
          at: 1798300800000,
          label: '17:00',
          iqama: 0,
          utcOffsetMin: 60,
          source: WidgetPrayerSource.computed,
        ),
      ],
    );

void main() {
  const premium = WidgetPremiumModel(active: true, accessUntil: 1800000000000, onExpiry: WidgetExpiryView.refresh);

  test('exact JSON format: nothing else, so no personal data', () {
    expect(_snapshot(premium: premium).toJson(), {
      'v': 1,
      'generatedAt': 1798278000000,
      'locale': 'en',
      'rtl': false,
      'strings': {
        'nextPrayer': 'Next prayer',
        'unlockTitle': 'Prayer times at a glance',
        'unlockCta': 'Unlock with Premium',
        'refreshTitle': 'Your prayer times need a refresh',
        'refreshCta': 'Open Nour',
      },
      'premium': {'active': true, 'accessUntil': 1800000000000, 'onExpiry': 'refresh'},
      'prayers': [
        {
          'slot': 'maghrib',
          'name': 'Maghrib',
          'at': 1798300800000,
          'label': '17:00',
          'iqama': 0,
          'utcOffsetMin': 60,
          'source': 'computed',
        },
      ],
    });
  });

  test('premium is absent until the server answered once', () {
    expect(_snapshot().toJson().containsKey('premium'), isFalse);
  });

  test('round trip', () {
    final snapshot = _snapshot(premium: premium);
    final json = (jsonDecode(jsonEncode(snapshot.toJson())) as Map).cast<String, dynamic>();
    expect(HomeWidgetSnapshotModel.fromJson(json), snapshot);
  });

  test('another version is not read', () {
    expect(HomeWidgetSnapshotModel.fromJson({..._snapshot().toJson(), 'v': 2}), isNull);
  });

  test('sameContentAs ignores generatedAt only', () {
    expect(_snapshot().sameContentAs(_snapshot(generatedAt: 1)), isTrue);
    expect(_snapshot().sameContentAs(_snapshot(premium: premium)), isFalse);
  });
}

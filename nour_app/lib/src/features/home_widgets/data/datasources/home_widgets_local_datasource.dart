import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../models/home_widget_snapshot_model.dart';

final homeWidgetsLocalDataProvider = Provider((ref) => HomeWidgetsLocalDatasource());

/// Bridge to the native home-screen widgets. The only file importing
/// `home_widget`: taps come back as https links through `app_links`, so
/// `HomeWidget.widgetClicked` must not be used.
class HomeWidgetsLocalDatasource {
  static const _appGroup = 'group.com.nourcommunity.nour';

  /// One key, one JSON string: a widget can never read half of an update.
  static const _snapshotKey = 'nour_widgets_snapshot';
  static const _iosPrayerKind = 'NourPrayerWidget';
  static const _androidPrayerReceiver = 'com.nourcommunity.nour.widgets.PrayerSmallWidgetReceiver';

  bool _ready = false;

  bool get isSupported => !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  Future<void> _ensureReady() async {
    if (_ready) return;
    if (Platform.isIOS) await HomeWidget.setAppGroupId(_appGroup);
    _ready = true;
  }

  /// Last written snapshot; null when missing, corrupt or of another version.
  Future<HomeWidgetSnapshotModel?> read() async {
    await _ensureReady();
    final raw = await HomeWidget.getWidgetData<String>(_snapshotKey);
    if (raw == null) return null;
    try {
      return HomeWidgetSnapshotModel.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<void> write(HomeWidgetSnapshotModel snapshot) async {
    await _ensureReady();
    await HomeWidget.saveWidgetData<String>(_snapshotKey, jsonEncode(snapshot.toJson()));
  }

  Future<void> reload() async {
    await _ensureReady();
    await HomeWidget.updateWidget(iOSName: _iosPrayerKind, qualifiedAndroidName: _androidPrayerReceiver);
  }

  /// Android only: redraws the widget at each of [times] with the app closed
  /// (iOS gets the same from its timeline). An empty list cancels them.
  Future<void> scheduleUpdates(List<DateTime> times) async {
    if (!Platform.isAndroid) return;
    await HomeWidget.scheduleWidgetUpdates(times, qualifiedAndroidName: _androidPrayerReceiver);
  }
}

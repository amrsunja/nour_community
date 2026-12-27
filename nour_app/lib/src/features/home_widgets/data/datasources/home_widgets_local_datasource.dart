import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_tap_batch_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../domain/home_widget_kind.dart';
import '../models/home_widget_snapshot_model.dart';

final homeWidgetsLocalDataProvider = Provider((ref) => HomeWidgetsLocalDatasource());

/// Bridge to the native home-screen widgets. The only file importing
/// `home_widget`: taps come back as https links through `app_links`, so
/// `HomeWidget.widgetClicked` must not be used.
///
/// Two stores, each with one writer: Flutter writes the snapshot, native code
/// writes the pending tasbih taps. Flutter asks for the taps through [_channel]
/// (`WidgetsBridge.swift`, `WidgetsBridge.kt`).
class HomeWidgetsLocalDatasource {
  static const _appGroup = 'group.com.nourcommunity.nour';

  /// One key, one JSON string: a widget can never read half of an update.
  static const _snapshotKey = 'nour_widgets_snapshot';
  static const _channel = MethodChannel('com.nourcommunity.nour/widgets');

  /// App-private (never shared with the widgets): `{userId: session}` as JSON.
  static const _sessionKey = 'home_widgets_session';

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

  Future<void> reload(Set<HomeWidgetKind> kinds) async {
    await _ensureReady();
    if (Platform.isIOS) {
      for (final kind in kinds) {
        await HomeWidget.updateWidget(iOSName: kind.iosKind);
      }
      return;
    }
    for (final kind in kinds) {
      for (final receiver in kind.androidReceivers) {
        await HomeWidget.updateWidget(qualifiedAndroidName: receiver);
      }
    }
  }

  /// Android only: redraws a widget at each of its times with the app closed
  /// (iOS gets the same from its timeline). An empty list cancels them.
  Future<void> scheduleUpdates(Map<String, List<DateTime>> timesByReceiver) async {
    if (!Platform.isAndroid) return;
    for (final entry in timesByReceiver.entries) {
      await HomeWidget.scheduleWidgetUpdates(entry.value, qualifiedAndroidName: entry.key);
    }
  }

  // ── Tasbih taps ───────────────────────────────────────────────────────────

  /// Random id standing for [userId] on this device, created on first use.
  Future<String> sessionFor(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final saved = jsonDecode(prefs.getString(_sessionKey) ?? '{}') as Map;
      if (saved[userId] case final String session) return session;
    } catch (_) {
      // Unreadable: a new session starts.
    }
    final session = const Uuid().v4();
    await prefs.setString(_sessionKey, jsonEncode({userId: session}));
    return session;
  }

  /// Closes the open batches of [session] and returns every closed one, oldest
  /// first. Later taps go to new batches. Taps of any other session are erased.
  Future<List<DhikrTapBatchModel>> closeTaps(String session) async {
    final rows = await _channel.invokeListMethod<Map<dynamic, dynamic>>('closeTaps', {'session': session});
    return [for (final row in rows ?? const <Map<dynamic, dynamic>>[]) ?DhikrTapBatchModel.fromMap(row)];
  }

  Future<void> deleteTaps(List<String> ids) => _channel.invokeMethod<void>('deleteTaps', {'ids': ids});

  /// Session ended: pending taps, chosen dhikr, saved logo and audio.
  Future<void> clearNative() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    await _channel.invokeMethod<void>('clear');
  }

  // ── Files ─────────────────────────────────────────────────────────────────

  /// Saves the mosque logo where the widgets can read it; the previous one is
  /// deleted.
  Future<void> saveLogo(String name, Uint8List png) =>
      _channel.invokeMethod<void>('saveLogo', {'name': name, 'bytes': png});

  Future<void> deleteLogo() => _channel.invokeMethod<void>('deleteLogo');

  // ── Ayah audio ────────────────────────────────────────────────────────────

  /// [onStarted] runs when a widget starts reciting: the app must be silent.
  void listenAudio(Future<void> Function() onStarted) {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'audioStarted') await onStarted();
    });
  }

  /// The app starts playing: the recitation of the widget stops.
  Future<void> stopAudio() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('stopAudio');
  }
}

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/routing/route_paths.dart';
import 'package:nour/src/core/utils/constants/constants.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;


/// Notification ID partitioning. Each feature owns a contiguous range so
/// re-scheduling can `cancel` the whole range without touching others.
abstract class NotificationIds {
  // Daily ayah — single repeating notification.
  static const int dailyAyah = 1000;

  // Prayers: 2000..2999 → 7 days × 5 prayers = 35 IDs used.
  // id = prayerBase + (dayOffset * 5) + slotIndex(0..4)
  static const int prayersBase = 2000;
  static const int prayersEnd = 2999;
  static const int prayersDaysAhead = 7;

  // Morning adhkar: 3000..3099 — one per day for [prayersDaysAhead] days.
  static const int morningAdhkarBase = 3000;
  static const int morningAdhkarEnd = 3099;

  // Evening adhkar: 4000..4099
  static const int eveningAdhkarBase = 4000;
  static const int eveningAdhkarEnd = 4099;

  // Remote pushes mirrored in the foreground (Android): 5000..5999
  static const int pushBase = 5000;
  static const int pushEnd = 5999;

  static bool isPush(int? id) => id != null && id >= pushBase && id <= pushEnd;

  /// Deep link opened when a local reminder with this [id] is tapped
  /// (docs/v2_premium/06 §2.2). Also the fallback for reminders scheduled
  /// before payloads existed. `null` for mirrored pushes (their payload is
  /// the push `data.link`).
  ///
  /// Adhkar reminders open the adhkar list (its "recommended now" card shows
  /// the morning / evening set): subcategory ids are database-generated, so
  /// `adhkar/<id>` can't be built reliably on the client.
  static String? linkFor(int? id) {
    if (id == null) return null;
    if (id == dailyAyah) return _link(RoutePaths.dailyAyah);
    if (id >= prayersBase && id <= prayersEnd) return _link(RoutePaths.prayerTimes);
    if (id >= morningAdhkarBase && id <= morningAdhkarEnd) return _link(RoutePaths.adhkarsList);
    if (id >= eveningAdhkarBase && id <= eveningAdhkarEnd) return _link(RoutePaths.adhkarsList);
    return null;
  }

  static String _link(String path) => '$website/$path';
}

/// A tapped local notification: [link] is routed to `DeepLinksServices.open`
/// by the deep link listener. [isPush] = an FCM push mirrored in the
/// foreground (Android).
class LocalNotificationTap {
  const LocalNotificationTap({required this.link, required this.isPush});

  final String link;
  final bool isPush;
}

final notificationsServicesProvider = Provider(
	(ref) => NotificationsServices()
);

class NotificationsServices {
  final notificationPlugin = FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  final _tapController = StreamController<LocalNotificationTap>.broadcast();
  LocalNotificationTap? _launchTap;

  /// Taps on local notifications while the app is running.
  Stream<LocalNotificationTap> get onTapped => _tapController.stream;

  /// The notification tap that launched the app (cold start), consumed once.
  LocalNotificationTap? takeLaunchTap() {
    final tap = _launchTap;
    _launchTap = null;
    return tap;
  }

  /// Registers the tap handlers without ever prompting: [initialize] asks for
  /// the iOS permission, so it only runs here when notifications are already
  /// allowed (otherwise no reminder can be on screen anyway).
  Future<void> initializeIfPermitted() async {
    if (_isInitialized) return;
    try {
      if (!await Permission.notification.isGranted) return;
      await initialize();
    } catch (e, st) {
      talker.handle(e, st, 'local notifications init');
    }
  }

  Future<bool> requestPermissions() async {
    final response = await Permission.notification.request();

    return response.isGranted;
  }

  Future<void>? _initializing;

  // Initialization (single flight: app start, onboarding, schedulers and the
  // deep link listener may all call it concurrently).
  Future<void> initialize() {
    if (_isInitialized) return Future.value();
    return _initializing ??= _initialize().whenComplete(() => _initializing = null);
  }

  Future<void> _initialize() async {
    if (_isInitialized) return ;

    // 1. Initialize the timezone database
    tz.initializeTimeZones();

    try {
      // Correctly accessing the identifier from the object
      // 2. Get the device's specific timezone string (e.g., "Africa/Cairo" or "Europe/London")
      final TimezoneInfo timeZoneInfo = await FlutterTimezone.getLocalTimezone();
      // 3. Set the local location so tz.local works
      tz.setLocalLocation(tz.getLocation(timeZoneInfo.identifier));
    } catch (e) {
      // Fallback if the platform fails to return a timezone
      tz.setLocalLocation(tz.getLocation('UTC'));
    }



    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings
    );

    await notificationPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onResponse,
    );
    _isInitialized = true;

    try {
      final launch = await notificationPlugin.getNotificationAppLaunchDetails();
      final response = launch?.notificationResponse;
      if ((launch?.didNotificationLaunchApp ?? false) && response != null) {
        _launchTap = _tapFor(response);
      }
    } catch (e, st) {
      talker.handle(e, st, 'local notifications launch details');
    }
  }

  void _onResponse(NotificationResponse response) {
    final tap = _tapFor(response);
    if (tap == null) return;
    // Nobody listens yet (deep link listener not started): keep it like a
    // launch tap so it's replayed once.
    _tapController.hasListener ? _tapController.add(tap) : _launchTap = tap;
  }

  LocalNotificationTap? _tapFor(NotificationResponse response) {
    if (response.notificationResponseType != NotificationResponseType.selectedNotification) {
      return null;
    }
    final payload = response.payload;
    final link = (payload != null && payload.isNotEmpty) ? payload : NotificationIds.linkFor(response.id);
    if (link == null) return null;
    return LocalNotificationTap(link: link, isPush: NotificationIds.isPush(response.id));
  }

  /// Default notification sound, bundled on both platforms:
  ///  - Android: `android/app/src/main/res/raw/long_pop.wav` (referenced by
  ///    resource name, no extension).
  ///  - iOS: `ios/Runner/long_pop.wav` (added to the Runner bundle resources).
  static const String _soundFile = 'long_pop'; // raw resource name (Android)
  static const String _iosSoundFile = 'long_pop.wav'; // bundle file (iOS)

  /// Android channel carrying the custom sound. The channel id is versioned
  /// (`_v2`) because a channel's sound is locked once the OS creates it —
  /// shipping a new id forces Android to recreate it with [_soundFile].
  static const String _channelId = 'nour_default_channel_v2';

  NotificationDetails notificationDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        'Nour Notifications',
        channelDescription:
            'Prayers, reminders and other Nour notifications',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(_soundFile),
      ),
      iOS: DarwinNotificationDetails(
        presentSound: true,
        sound: _iosSoundFile,
      ),
    );
  }

  void showSimpleNotification() async {
    /*
    await notificationPlugin.show(
      0,
      'Hello from Nour!',
      'This is a simple notification.',
      notificationDetails(),
    );
    */
  }

  // Helper to get the next instance of a specific time
  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    
    // If the time has already passed today, schedule for tomorrow
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required int hour,
    int minute = 0,
    required int atMinute,
  }) async {
    await notificationPlugin.zonedSchedule(
      id, // Unique ID
      title,
      body,
      _nextInstanceOfTime(hour, minute),
      notificationDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time, // This makes it repeat daily
      payload: NotificationIds.linkFor(id),
    );
  }

  /// Schedule a one-time notification at an exact instant (already in `tz.local`).
  /// Used for prayers / adhkar where each day's time differs.
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
  }) async {
    if (!_isInitialized) await initialize();
    if (when.isBefore(tz.TZDateTime.now(tz.local))) return;
    await notificationPlugin.zonedSchedule(
      id,
      title,
      body,
      when,
      notificationDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: NotificationIds.linkFor(id),
    );
  }

  /// Schedule a daily-repeating notification at HH:mm in local time.
  Future<void> scheduleDailyAt({
    required int id,
    required String title,
    required String body,
    required int hour,
    int minute = 0,
  }) async {
    if (!_isInitialized) await initialize();
    await notificationPlugin.zonedSchedule(
      id,
      title,
      body,
      _nextInstanceOfTime(hour, minute),
      notificationDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: NotificationIds.linkFor(id),
    );
  }

  Future<void> removeScheduledNotifications(int id) async {
    await notificationPlugin.cancel(id);
  }

  /// Cancel every scheduled notification whose id falls inside [start, end].
  Future<void> cancelRange(int start, int end) async {
    final pending = await notificationPlugin.pendingNotificationRequests();
    for (final n in pending) {
      if (n.id >= start && n.id <= end) {
        await notificationPlugin.cancel(n.id);
      }
    }
  }

  Future<void> removeAllNotifications() async {
    await notificationPlugin.cancelAll();
  }
}

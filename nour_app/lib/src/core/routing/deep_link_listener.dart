import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/notifications/notifications_services.dart';
import 'package:nour/src/core/utils/talker/talker.dart';

import 'deep_links_services.dart';

final deepLinkListenerProvider = Provider((ref) {
  final listener = DeepLinkListener(
    deepLinks: ref.read(deepLinksServicesProvider),
    notifications: ref.read(notificationsServicesProvider),
  );
  ref.onDispose(listener.dispose);
  return listener;
});

/// Feeds OS links (universal links / verified app links, cold + warm start)
/// and local notification taps into [DeepLinksServices.open]
/// (docs/v2_premium/06 §2.2). Started once by `RootPage` after the auth
/// bootstrap; links that arrive before the session is ready are queued by
/// [DeepLinksServices].
///
/// Flutter's own deep linking is disabled (Info.plist
/// `FlutterDeepLinkingEnabled`, AndroidManifest `flutter_deeplinking_enabled`)
/// so no raw path ever reaches auto_route directly.
class DeepLinkListener {
  DeepLinkListener({required this.deepLinks, required this.notifications});

  final DeepLinksServices deepLinks;
  final NotificationsServices notifications;

  /// The platform plugins replay the launch link on the first stream listen
  /// too; this window drops that echo of [AppLinks.getInitialLink].
  static const _initialEchoWindow = Duration(seconds: 5);

  bool _started = false;
  StreamSubscription<Uri>? _linkSub;
  StreamSubscription<LocalNotificationTap>? _tapSub;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await _listenOsLinks();
    await _listenLocalNotifications();
  }

  Future<void> _listenOsLinks() async {
    try {
      final appLinks = AppLinks();
      final initial = await appLinks.getInitialLink();
      final listenedAt = DateTime.now();
      var echoPending = initial != null;
      if (initial != null) {
        unawaited(deepLinks.open(initial, source: DeepLinkSource.os));
      }
      _linkSub = appLinks.uriLinkStream.listen(
        (uri) {
          if (echoPending) {
            echoPending = false;
            final isEcho = uri == initial &&
                DateTime.now().difference(listenedAt) < _initialEchoWindow;
            if (isEcho) return;
          }
          deepLinks.open(uri, source: DeepLinkSource.os);
        },
        onError: (Object e, StackTrace st) => talker.handle(e, st, 'deeplink stream'),
      );
    } catch (e, st) {
      talker.handle(e, st, 'deeplink listener');
    }
  }

  Future<void> _listenLocalNotifications() async {
    // Registers onDidReceiveNotificationResponse without prompting.
    await notifications.initializeIfPermitted();
    _tapSub = notifications.onTapped.listen(_onTap);
    final launch = notifications.takeLaunchTap();
    if (launch != null) await _onTap(launch);
  }

  Future<void> _onTap(LocalNotificationTap tap) => deepLinks.openString(
        tap.link,
        source: tap.isPush ? DeepLinkSource.push : DeepLinkSource.localNotification,
      );

  void dispose() {
    _linkSub?.cancel();
    _tapSub?.cancel();
  }
}

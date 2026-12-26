import 'package:nour/src/features/premium/data/models/premium_status_model.dart';

import '../data/models/home_widget_snapshot_model.dart';

/// Extra time given to a subscription that may have renewed while the app
/// stayed closed. After it the widget asks to open Nour, never to buy again.
const widgetRenewalMargin = Duration(days: 7);

/// Reduces the server status to the date rule native code applies
/// (docs/HOME_WIDGETS_IMPLEMENTATION.md §4.3). Soft gate only: the server
/// stays the authority for everything it stores or computes.
WidgetPremiumModel widgetPremiumAccess(PremiumStatusModel status) {
  if (!status.isPremium) return WidgetPremiumModel.inactive;

  final expiresAt = status.expiresAt;
  if (expiresAt == null) {
    return const WidgetPremiumModel(active: true, accessUntil: null, onExpiry: WidgetExpiryView.refresh);
  }
  if (status.willRenew == false) {
    return WidgetPremiumModel(
      active: true,
      accessUntil: expiresAt.millisecondsSinceEpoch,
      onExpiry: WidgetExpiryView.locked,
    );
  }
  return WidgetPremiumModel(
    active: true,
    accessUntil: expiresAt.add(widgetRenewalMargin).millisecondsSinceEpoch,
    onExpiry: WidgetExpiryView.refresh,
  );
}

/// `premium` section to write, without ever turning a loading or offline
/// state into "not Premium" (§5.4).
///
/// * the server answered this session → its status;
/// * offline cache applied → the previous section when it is already active
///   (it knows `willRenew`, the cache doesn't), otherwise the cache;
/// * nothing known → the previous section, unchanged.
WidgetPremiumModel? resolveWidgetPremium({
  required PremiumStatusModel status,
  required bool serverConfirmed,
  required bool fromCache,
  required WidgetPremiumModel? previous,
}) {
  if (serverConfirmed) return widgetPremiumAccess(status);
  if (fromCache && !(previous?.active ?? false)) return widgetPremiumAccess(status);
  return previous;
}

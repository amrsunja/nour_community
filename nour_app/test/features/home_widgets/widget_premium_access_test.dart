import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_snapshot_model.dart';
import 'package:nour/src/features/home_widgets/domain/widget_premium_access.dart';
import 'package:nour/src/features/premium/data/models/premium_status_model.dart';

void main() {
  final expiresAt = DateTime.utc(2027, 1, 10, 12);
  int ms(DateTime d) => d.millisecondsSinceEpoch;

  group('widgetPremiumAccess (§4.3)', () {
    test('not Premium', () {
      expect(
        widgetPremiumAccess(PremiumStatusModel.free),
        const WidgetPremiumModel(active: false, accessUntil: null, onExpiry: WidgetExpiryView.locked),
      );
    });

    test('no expiry date', () {
      expect(
        widgetPremiumAccess(const PremiumStatusModel(isPremium: true)),
        const WidgetPremiumModel(active: true, accessUntil: null, onExpiry: WidgetExpiryView.refresh),
      );
    });

    test('will not renew: locks at the expiry', () {
      expect(
        widgetPremiumAccess(PremiumStatusModel(isPremium: true, expiresAt: expiresAt, willRenew: false)),
        WidgetPremiumModel(active: true, accessUntil: ms(expiresAt), onExpiry: WidgetExpiryView.locked),
      );
    });

    test('renews or unknown: 7 more days, then asks to open Nour', () {
      for (final willRenew in [true, null]) {
        expect(
          widgetPremiumAccess(PremiumStatusModel(isPremium: true, expiresAt: expiresAt, willRenew: willRenew)),
          WidgetPremiumModel(
            active: true,
            accessUntil: ms(DateTime.utc(2027, 1, 17, 12)),
            onExpiry: WidgetExpiryView.refresh,
          ),
        );
      }
    });
  });

  group('resolveWidgetPremium (§5.4)', () {
    const active = WidgetPremiumModel(active: true, accessUntil: 42, onExpiry: WidgetExpiryView.locked);

    test('loading or unreachable server keeps the previous section', () {
      WidgetPremiumModel? resolve(WidgetPremiumModel? previous) => resolveWidgetPremium(
            status: PremiumStatusModel.free,
            serverConfirmed: false,
            fromCache: false,
            previous: previous,
          );
      expect(resolve(active), active);
      expect(resolve(null), isNull);
    });

    test('offline cache never replaces a more precise active section', () {
      WidgetPremiumModel? resolve(WidgetPremiumModel? previous) => resolveWidgetPremium(
            status: const PremiumStatusModel(isPremium: true),
            serverConfirmed: false,
            fromCache: true,
            previous: previous,
          );
      expect(resolve(active), active);
      expect(resolve(WidgetPremiumModel.inactive)!.active, isTrue);
      expect(resolve(null)!.active, isTrue);
    });

    test('a server answer always wins', () {
      expect(
        resolveWidgetPremium(
          status: PremiumStatusModel.free,
          serverConfirmed: true,
          fromCache: false,
          previous: active,
        ),
        WidgetPremiumModel.inactive,
      );
    });
  });
}

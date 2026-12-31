import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/gen/app_localizations_en.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/features/impact/data/datasources/impact_remote_datasource.dart';
import 'package:nour/src/features/impact/data/impact_repo.dart';
import 'package:nour/src/features/impact/data/models/impact_project_model.dart';
import 'package:nour/src/features/impact/data/models/impact_project_tier_model.dart';
import 'package:nour/src/features/impact/ui/pages/impact_project_detail_page.dart';
import 'package:nour/src/features/impact/ui/state_management/impact_project_detail_provider.dart';
import 'package:nour/src/features/impact/ui/state_management/impact_project_detail_state.dart';
import 'package:nour/src/features/payments/data/models/payout_model.dart';
import 'package:nour/src/features/payments/ui/state_management/project_payouts_provider.dart';
import 'package:nour/src/features/settings/ui/state_management/app_config_provider.dart';
import 'package:nour/src/features/tools/data/datasources/zakat_local_datasource.dart';
import 'package:nour/src/features/tools/data/datasources/zakat_remote_datasource.dart';
import 'package:nour/src/features/tools/data/zakat_repo.dart';
import 'package:nour/src/features/tools/ui/pages/zakat_calculator_page.dart';
import 'package:nour/src/features/tools/ui/state_management/zakat_calculator_provider.dart';

const _project = ImpactProjectModel(
  id: 1,
  organizationId: 1,
  categoryId: 1,
  titleEn: 'Water well',
  titleFr: '',
  titleAr: '',
  subtitleEn: '',
  subtitleFr: '',
  subtitleAr: '',
  descriptionEn: '',
  descriptionFr: '',
  descriptionAr: '',
  coverImageUrl: null,
  requiredAmount: 1000,
  collectedAmount: 100,
  currency: 'EUR',
  donorsCount: 0,
  eligibleForZakat: true,
  position: 0,
  tiers: [
    ImpactProjectTierModel(
      id: 1,
      impactProjectId: 1,
      amount: 10,
      position: 0,
      titleEn: 'Daily food parcel',
      titleFr: '',
      titleAr: '',
    ),
  ],
);

class _FakeConfig extends AppConfigPresenter {
  _FakeConfig(bool impactDonations) {
    state = AppConfigState(loaded: true, impactDonationsEnabled: impactDonations);
  }
}

class _FakeDetail extends ImpactProjectDetailPresenter {
  _FakeDetail(Ref ref)
      : super(
          ref: ref,
          projectId: 1,
          repo: ImpactRepo(remoteDatasource: ImpactRemoteDatasource()),
          appEvents: AppEvents(),
        ) {
    state = const ImpactProjectDetailState(project: _project);
  }
}

/// No Nisab fetch: only the buttons matter here.
class _FakeZakat extends ZakatCalculatorPresenter {
  _FakeZakat() : super(ZakatRepo(remote: ZakatRemoteDatasource(), local: ZakatLocalDatasource()));

  @override
  void init() {}
}

void main() {
  final l10n = AppLocalizationsEn();

  Future<void> pump(WidgetTester tester, Widget page, {required bool enabled}) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        l10nProvider.overrideWithValue(l10n),
        appConfigProvider.overrideWith((ref) => _FakeConfig(enabled)),
        impactProjectDetailProvider(1).overrideWith(_FakeDetail.new),
        projectPayoutsProvider(1).overrideWith((ref) async => <PayoutModel>[]),
        zakatCalculatorProvider.overrideWith((ref) => _FakeZakat()),
      ],
      child: UITheme(
        data: UIThemeData.dark(),
        child: MaterialApp(
          localizationsDelegates: AppLocale.localizationsDelegates,
          home: page,
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
  }

  test('ON when the app_config row is missing', () {
    expect(const AppConfigState().impactDonationsEnabled, isTrue);
  });

  for (final enabled in [true, false]) {
    final shown = enabled ? findsOneWidget : findsNothing;

    testWidgets('project page, flag $enabled', (tester) async {
      await pump(tester, const ImpactProjectDetailPage(projectId: 1), enabled: enabled);
      expect(find.text('Water well'), findsOneWidget, reason: 'the project stays visible');
      expect(find.text(l10n.impact_donate_now), shown);
      expect(find.text('Daily food parcel'), shown);
    });

    testWidgets('zakat calculator, flag $enabled', (tester) async {
      await pump(tester, const ZakatCalculatorPage(), enabled: enabled);
      expect(find.text(l10n.zakat_reset), findsOneWidget, reason: 'the calculator stays usable');
      expect(find.text(l10n.zakat_give), shown);
    });
  }
}

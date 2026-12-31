import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/design_system/design_system.dart';

void main() {
  late int backs;
  late int actions;

  setUp(() {
    backs = 0;
    actions = 0;
  });

  Future<void> pump(WidgetTester tester, Widget child, {String lang = 'en'}) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: UITheme(
          data: UIThemeData.dark(),
          child: Scaffold(body: Align(alignment: Alignment.topCenter, child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget appBar() => UIAppBar(
    title: 'A title long enough to reach both sides of the bar',
    onBack: () => backs++,
    leadingIcons: [UITap(onTap: () => actions++, child: const SizedBox(width: 40, height: 40))],
  );

  testWidgets('app bar: 56 px tap area from the edge, icon still at 12 px', (tester) async {
    await pump(tester, appBar());
    expect(tester.getRect(find.byType(SvgPicture)), const Rect.fromLTWH(12, 16, 24, 24));

    for (final p in const [Offset(1, 1), Offset(54, 1), Offset(1, 54), Offset(54, 54), Offset(24, 28)]) {
      await tester.tapAt(p);
    }
    expect(backs, 5);

    await tester.tapAt(const Offset(368, 28));
    await tester.tapAt(const Offset(200, 28));
    expect(actions, 1);
    expect(backs, 5);
  });

  testWidgets('app bar: mirrored in RTL', (tester) async {
    await pump(tester, appBar(), lang: 'ar');
    expect(tester.getRect(find.byType(UIBackButton)), const Rect.fromLTWH(344, 0, 56, 56));
    await tester.tapAt(const Offset(398, 1));
    await tester.tapAt(const Offset(346, 54));
    expect(backs, 2);
    await tester.tapAt(const Offset(32, 28));
    expect(actions, 1);
  });

  testWidgets('overlay: tappable past a short header, page layout untouched', (tester) async {
    await pump(
      tester,
      UIBackButtonOverlay(
        onBack: () => backs++,
        start: 16,
        top: 4,
        child: const Column(children: [SizedBox(height: 32), Expanded(child: SizedBox(key: Key('page')))]),
      ),
    );
    expect(tester.getRect(find.byType(SvgPicture)), const Rect.fromLTWH(16, 4, 24, 24));
    expect(tester.getTopLeft(find.byKey(const Key('page'))).dy, 32);
    expect(tester.getSize(find.byType(UIBackButton)).height, greaterThanOrEqualTo(44));
    await tester.tapAt(const Offset(1, 1));
    await tester.tapAt(const Offset(58, 42));
    expect(backs, 2);
  });
}

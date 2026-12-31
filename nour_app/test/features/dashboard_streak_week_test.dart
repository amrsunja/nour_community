import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/gen/app_localizations.dart';

void main() {
  test('the streak text is translated and shows the count', () {
    final english = lookupAppLocalizations(const Locale('en'));
    expect(english.dashboard_streak_message(1), "You're on a 1-day streak!");
    expect(english.dashboard_streak_message(5), "You're on a 5-day streak!");

    expect(AppLocalizations.supportedLocales, hasLength(11));
    for (final locale in AppLocalizations.supportedLocales) {
      final text = lookupAppLocalizations(locale).dashboard_streak_message(5);
      expect(text, contains('5'), reason: '$locale');
      if (locale.languageCode != 'en') {
        expect(
          text,
          isNot(english.dashboard_streak_message(5)),
          reason: '$locale',
        );
      }
    }
  });

  testWidgets('tapping the week shows the given text', (tester) async {
    final message = lookupAppLocalizations(
      const Locale('fr'),
    ).dashboard_streak_message(1);
    await tester.pumpWidget(
      MaterialApp(
        home: UITheme(
          data: UIThemeData.dark(),
          child: Scaffold(
            body: UIStreakWeek(
              states: const [
                UIStreakDayState.missed,
                UIStreakDayState.missed,
                UIStreakDayState.interrupted,
                UIStreakDayState.missed,
                UIStreakDayState.actual,
              ],
              streakCount: 1,
              message: message,
            ),
          ),
        ),
      ),
    );
    expect(find.text(message), findsNothing);
    await tester.tap(find.byType(UIStreakWeek));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(message), findsOneWidget);
    await tester.pumpAndSettle();
  });
}

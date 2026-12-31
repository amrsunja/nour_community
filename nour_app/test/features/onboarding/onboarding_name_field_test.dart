import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:multiple_result/multiple_result.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/gen/app_localizations_en.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/typedefs.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/onboarding/ui/widgets/onboarding_screen_9.dart';
import 'package:nour/src/features/profile/data/datasources/profile_remote_datasource.dart';
import 'package:nour/src/features/profile/data/models/profile_model.dart';
import 'package:nour/src/features/profile/data/profile_repo.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';

ProfileModel _profile(String? name) => ProfileModel.fromJson({
      'id': 'u1',
      'name': name,
      'onboarding_completed': false,
      'last_onboarding_screen': 10,
      'daily_practice_time': 5,
      'current_streak': 0,
      'earned_ajr_count': 0,
      'is_admin': false,
    });

class _FakeRepo extends ProfileRepo {
  _FakeRepo() : super(remoteDatasource: ProfileRemoteDatasource());

  final savedNames = <String>[];

  @override
  Future<SuccessOrError<void>> updateName(String name) async {
    savedNames.add(name);
    return const Success(null);
  }
}

class _FakeProfile extends ProfilePresenter {
  _FakeProfile(_FakeRepo repo, String? name)
      : super(repo: repo, appEvents: AppEvents(), locale: AppLocalizationsEn()) {
    state = state.copyWith(profile: _profile(name));
  }
}

Future<void> _pump(WidgetTester tester, {required AuthSession session, String? name}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        l10nProvider.overrideWithValue(AppLocalizationsEn()),
        authSessionProvider.overrideWithValue(session),
        profileProvider.overrideWith((ref) => _FakeProfile(_FakeRepo(), name)),
      ],
      child: UITheme(
        data: UIThemeData.dark(),
        child: const MaterialApp(home: Scaffold(body: OnboardingScreen9())),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  group('name field on the last onboarding screen', () {
    testWidgets('Apple account: never asked, even when Apple sent no name', (tester) async {
      await _pump(tester, session: const AuthSession(isAnonymous: false, isAppleAccount: true));
      expect(find.byType(UIInputField), findsNothing);
      expect(find.text("What's your gender?"), findsOneWidget);
    });

    testWidgets('Google account with a name: not asked again', (tester) async {
      await _pump(tester, session: const AuthSession(isAnonymous: false), name: 'Amina');
      expect(find.byType(UIInputField), findsNothing);
    });

    testWidgets('connected account without a name: asked, marked optional', (tester) async {
      await _pump(tester, session: const AuthSession(isAnonymous: false));
      expect(find.byType(UIInputField), findsOneWidget);
      expect(find.textContaining('optional'), findsOneWidget);
    });

    testWidgets('anonymous user: still asked', (tester) async {
      await _pump(tester, session: const AuthSession(isAnonymous: true), name: 'Amina');
      expect(find.byType(UIInputField), findsOneWidget);
    });
  });

  group('fillMissingName', () {
    test('fills an empty profile name', () async {
      final repo = _FakeRepo();
      final presenter = _FakeProfile(repo, ' ');
      await presenter.fillMissingName('Amina');
      expect(repo.savedNames, ['Amina']);
      expect(presenter.state.profile?.name, 'Amina');
    });

    test('never replaces a name typed by the user', () async {
      final repo = _FakeRepo();
      final presenter = _FakeProfile(repo, 'Oum Yassine');
      await presenter.fillMissingName('Amina');
      expect(repo.savedNames, isEmpty);
      expect(presenter.state.profile?.name, 'Oum Yassine');
    });
  });
}

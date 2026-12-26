import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/routing/app_router.gr.dart';
import 'package:nour/src/features/mosques/ui/state_management/my_mosque_provider.dart';
import 'package:nour/src/core/routing/route_paths.dart';
import 'package:nour/src/features/dua_wall/data/models/dua_wall_my_dua_model.dart';
import 'package:nour/src/features/dua_wall/data/models/dua_wall_post_model.dart';
import 'package:nour/src/features/quiz_history/data/models/quiz_history_models.dart';
import 'package:nour/src/features/payments/data/models/tx_enums.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';

import 'app_router.dart';

abstract class NavigationServices {
	void pop();

	void toSignIn();
	/// Pushes the sign-in page over the current stack (account link from an
	/// anonymous session). Resolves `true` once an account is linked.
	Future<bool> pushSignIn({SignInReason reason = SignInReason.generic});
	void toRoot();
	void toWelcome();
	/// [resetStack] rebuilds the stack as Welcome → ProfileType (used when
	/// coming back from the onboarding / mosque onboarding flows).
	void toProfileType({bool resetStack = false});
	void toMosqueOnboarding();
	void toMosqueReview();
	void toMosqueAdmin();
	/// Mosque account: admin shell when approved, review page otherwise.
	void toMosqueAdminOrReview();
	void toPushSettings();

	// Mosques (worshipper side)
	void toMosqueSearch();
	void toMosqueProfile({required int mosqueId, String? tab, int? postId});
	void toMosqueBecomeMember({required int mosqueId});
	void toMosqueCampaign({required int mosqueId, required int campaignId});
	Future<bool?> toMosqueCheckout({
		required int mosqueId,
		required double amount,
		required String frequency,
		int? campaignId,
		int? membershipId,
	});
	void toMosqueReward({
		required int mosqueId,
		required double amount,
		required String frequency,
		int? campaignId,
		int? membershipId,
	});
	void toMosqueAdminSadaqaSettings();
	void toMosqueAdminFundraisingSettings();
	void toMosqueAdminStripe();
	void toMosqueAdminCampaignForm({int? campaignId});
	void toMosqueAdminCampaign(int campaignId);
	void toMosqueAdminCampaigns();
	void toMosqueAdminDonors();
	void toMosqueAdminReceipts();
	void toMosqueAdminTaxSettings();
	void toMyMosqueReceipts();
	void toHome({bool openSignIn = false});
	void navigateToHome();
	void toSettings();
	void toProfile();
	void toProfileStatistics();
	void toAdminDashboard();
	void toAccountInformation();
	void toWebView({required String url, required String title});
	void toFavorites();
	void toOnboarding();

	void toDhikrsList();
	void toAdhkarsList();
	void toAdhkarDetail({required int subcategoryId, int? initialAdhkarId});
	void toDhikr({required int selectedId});

	void toImpactProjectDetail({required int projectId});

	// Payments
	void toCheckout({
		required int projectId,
		required double amount,
		required DonationFrequency frequency,
		bool isZakat = false,
	});
	void toDonationReward({
		required int projectId,
		required double amount,
		required DonationFrequency frequency,
		bool replace = false,
	});
	void toMyDonations({bool replace = false});
	void toZakatCheckout();
	void toZakatReward({bool replace = false});

	void toSurahDetail({required int surahNumber});
	void toAyahReader({required int surahNumber, int initialAyah, bool recordProgress});
	void toDailyAyah();
	void toQuranPlayer();

	void toHadithCollectionDetail({required int collectionId});
	void toHadithReader({required int collectionId, required int initialHadithId, bool recordProgress});

	void toDuaLibrary();
	void toDuaReader({required int initialDuaId, bool recordProgress});
	void toDailyDua();

	// Dua Wall
	/// Opens the wall, on [initialDua] when given (e.g. a dua tapped on the
	/// dashboard), otherwise on the first dua.
	void toDuaWall({DuaWallPostModel? initialDua});
	/// Create (or edit, with [editing]) a dua. Resolves with the saved dua.
	Future<DuaWallMyDuaModel?> toDuaWallCreate({DuaWallMyDuaModel? editing});
	/// "Your dua is shared" confirmation, replacing the create page.
	void toDuaWallShared({required DuaWallMyDuaModel dua});
	void toDuaWallMine();

	// Quiz History
	void toQuizHistory();
	Future<void> toQuizHistoryMap({required String universeId});
	/// Plays a started attempt. Resolves with the level result (null when the
	/// player left before the end).
	Future<QhFinishResult?> toQuizHistoryGame({required QhAttempt attempt});
	/// Leaves the Dua Wall flow: pops the pages stacked over the navbar and
	/// selects the Dashboard tab ("Go back to home").
	void backToDashboard();

	void toQuiz();

	void toPrayerTimes();
	void toHijriCalendar();
	void toQiblaFinder();
	void toZakatCalculator();

	void toStreakReward({required int streakDay});
	void toDailyDhikrReward({required int dhikrCompleted, required int ajrEarned});

	void toRemindersSettings();
	void toFavoriteReciterSettings();
	void toLanguageSettings();

	// Premium (docs/v2_premium/04)
	/// Opens the paywall for [ctx]. With [overHome] the stack is rebuilt as
	/// Home → Paywall (end of onboarding). With [fromGate] the paywall pops
	/// with its [PaywallResult] instead of replacing itself with the welcome
	/// screen (the gate shows it, then continues the gated action).
	Future<PaywallResult?> toPaywall({required PaywallContext ctx, bool overHome = false, bool fromGate = false});
	Future<void> toPremiumWelcome({String? plan, bool replace = false});
	void toManageSubscription();

	// Family Pack (docs/v2_premium/05)
	void toFamilyHub({bool openInvite = false, bool replace = false});
	void toFamilyJoin({String? code, String entry = 'typed'});
	Future<String?> toFamilyScan();
}

/// Why the sign-in page was opened (changes its subtitle only).
enum SignInReason { generic, premium, family }

class NavigationServicesImpl implements NavigationServices {
	final AppRouter router;
	final Ref ref;

	NavigationServicesImpl({
		required this.router,
		required this.ref,
	});

  @override
  void pop() => router.pop();

  @override
  void toSignIn() {
		router.replaceAll([SignInRoute()]);
  }

  @override
  Future<bool> pushSignIn({SignInReason reason = SignInReason.generic}) async {
		final res = await router.push<bool>(SignInRoute(reason: reason));
		return res ?? false;
  }

  @override
  void toRoot() {
		router.replaceAll([RootRoute()]);
  }

  @override
  void toOnboarding() {
		router.replaceAll([OnboardingRoute()]);
  }

  @override
  void toWelcome() {
		router.replaceAll([const WelcomeRoute()]);
  }

  @override
  void toProfileType({bool resetStack = false}) {
		if (resetStack) {
			router.replaceAll([const WelcomeRoute(), const ProfileTypeRoute()]);
			return;
		}
		router.push(const ProfileTypeRoute());
  }

  @override
  void toMosqueOnboarding() {
		router.replaceAll([const MosqueOnboardingRoute()]);
  }

  @override
  void toMosqueReview() {
		router.replaceAll([const MosqueReviewRoute()]);
  }

  @override
  void toMosqueAdmin() {
		router.replaceAll([const MosqueAdminShellRoute()]);
  }

  @override
  void toMosqueAdminOrReview() {
		final approved = ref.read(myMosqueProvider).isApproved;
		router.replaceAll([approved ? const MosqueAdminShellRoute() : const MosqueReviewRoute()]);
  }

  @override
  void toPushSettings() {
		router.push(const PushSettingsRoute());
  }

  @override
  void toMosqueSearch() {
		router.push(const MosqueSearchRoute());
  }

  @override
  void toMosqueProfile({required int mosqueId, String? tab, int? postId}) {
		router.push(MosqueProfileRoute(mosqueId: mosqueId, tab: tab, postId: postId));
  }

  @override
  void toMosqueBecomeMember({required int mosqueId}) {
		router.push(MosqueBecomeMemberRoute(mosqueId: mosqueId));
  }

  @override
  void toMosqueCampaign({required int mosqueId, required int campaignId}) {
		router.push(MosqueCampaignRoute(mosqueId: mosqueId, campaignId: campaignId));
  }

  @override
  Future<bool?> toMosqueCheckout({
		required int mosqueId,
		required double amount,
		required String frequency,
		int? campaignId,
		int? membershipId,
	}) {
		return router.push<bool?>(MosqueCheckoutRoute(
			mosqueId: mosqueId,
			amount: amount,
			frequency: frequency,
			campaignId: campaignId,
			membershipId: membershipId,
		));
  }

  @override
  void toMosqueReward({
		required int mosqueId,
		required double amount,
		required String frequency,
		int? campaignId,
		int? membershipId,
	}) {
		router.push(MosqueRewardRoute(
			mosqueId: mosqueId,
			amount: amount,
			frequency: frequency,
			campaignId: campaignId,
			membershipId: membershipId,
		));
  }

  @override
  void toMosqueAdminSadaqaSettings() => router.push(const MosqueAdminSadaqaSettingsRoute());
  @override
  void toMosqueAdminFundraisingSettings() => router.push(const MosqueAdminFundraisingSettingsRoute());
  @override
  void toMosqueAdminStripe() => router.push(const MosqueAdminStripeRoute());
  @override
  void toMosqueAdminCampaignForm({int? campaignId}) => router.push(MosqueAdminCampaignFormRoute(campaignId: campaignId));
  @override
  void toMosqueAdminCampaign(int campaignId) => router.push(MosqueAdminCampaignRoute(campaignId: campaignId));
  @override
  void toMosqueAdminCampaigns() => router.push(const MosqueAdminCampaignsRoute());

  void toMosqueAdminDonors() => router.push(const MosqueAdminDonorsRoute());
  @override
  void toMosqueAdminReceipts() => router.push(MosqueAdminReceiptsRoute());

  @override
  void toMosqueAdminTaxSettings() => router.push(const MosqueAdminTaxSettingsRoute());
  @override
  void toMyMosqueReceipts() => router.push(MosqueAdminReceiptsRoute(mine: true));

  @override
  void navigateToHome() {
		router.navigate(HomeRouterRoute());
  }

  @override
  void toHome({bool openSignIn = false}) {
		router.replaceAll([HomeRouterRoute(), if (openSignIn) SignInRoute()]);
  }

  @override
  void toSettings() {
		router.pushPath(RoutePaths.settings);
  }

  @override
  void toProfile() {
		router.push(ProfileRoute());
  }

  @override
  void toProfileStatistics() {
		router.push(ProfileStatisticsRoute());
  }

  @override
  void toAdminDashboard() {
		router.push(AdminDashboardRoute());
  }

  @override
  void toAccountInformation() {
		router.push(AccountInformationRoute());
  }

  @override
  void toWebView({required String url, required String title}) {
		router.push(WebViewRoute(url: url, title: title));
  }

  @override
  void toFavorites() {
		router.push(FavoritesRoute());
  }

  @override
  void toDhikrsList() {
		router.push(DhikrsListRoute());
  }

  @override
  void toAdhkarsList() {
		router.push(AdhkarsListRoute());
  }

  @override
  void toAdhkarDetail({required int subcategoryId, int? initialAdhkarId}) {
		router.push(AdhkarDetailRoute(
			subcategoryId: subcategoryId,
			initialAdhkarId: initialAdhkarId,
		));
  }

  @override
  void toDhikr({required int selectedId}) {
		router.push(DhikrRoute(selectedId: selectedId));
  }

  @override
  void toImpactProjectDetail({required int projectId}) {
		router.push(ImpactProjectDetailRoute(projectId: projectId));
  }

  @override
  void toCheckout({
		required int projectId,
		required double amount,
		required DonationFrequency frequency,
		bool isZakat = false,
	}) {
		router.push(CheckoutRoute(
			projectId: projectId,
			amount: amount,
			frequency: frequency.name,
			isZakat: isZakat,
		));
  }

  @override
  void toDonationReward({
		required int projectId,
		required double amount,
		required DonationFrequency frequency,
		bool replace = false,
	}) {
		final route = DonationRewardRoute(
			projectId: projectId,
			amount: amount,
			frequency: frequency.name,
		);
		replace ? router.replace(route) : router.push(route);
  }

  @override
  void toMyDonations({bool replace = false}) {
		replace ? router.replace(MyDonationsRoute()) : router.push(MyDonationsRoute());
  }

  @override
  void toZakatCheckout() {
		router.push(const ZakatCheckoutRoute());
  }

  @override
  void toZakatReward({bool replace = false}) {
		replace
			? router.replace(const ZakatRewardRoute())
			: router.push(const ZakatRewardRoute());
  }

  @override
  void toSurahDetail({required int surahNumber}) {
		router.push(SurahDetailRoute(surahNumber: surahNumber));
  }

  @override
  void toAyahReader({required int surahNumber, int initialAyah = 1, bool recordProgress = true}) {
		router.push(AyahReaderRoute(
			surahNumber: surahNumber,
			initialAyah: initialAyah,
			recordProgress: recordProgress,
		));
  }

  @override
  void toDailyAyah() {
		router.push(DailyAyahRoute());
  }

  @override
  void toQuranPlayer() {
		router.push(const QuranPlayerRoute());
  }

  @override
  void toHadithCollectionDetail({required int collectionId}) {
		router.push(HadithCollectionDetailRoute(collectionId: collectionId));
  }

  @override
  void toHadithReader({required int collectionId, required int initialHadithId, bool recordProgress = true}) {
		router.push(HadithDetailRoute(
			collectionId: collectionId,
			initialHadithId: initialHadithId,
			recordProgress: recordProgress,
		));
  }

  @override
  void toDuaLibrary() {
		router.push(DuaListRoute());
  }

  @override
  void toDuaWall({DuaWallPostModel? initialDua}) {
		router.push(DuaWallRoute(initialDua: initialDua));
  }

  @override
  Future<DuaWallMyDuaModel?> toDuaWallCreate({DuaWallMyDuaModel? editing}) {
		return router.push<DuaWallMyDuaModel>(DuaWallCreateRoute(editing: editing));
  }

  @override
  void toDuaWallShared({required DuaWallMyDuaModel dua}) {
		router.replace(DuaWallSharedRoute(dua: dua));
  }

  @override
  void toDuaWallMine() {
		router.push(const DuaWallMineRoute());
  }

  @override
  void toQuizHistory() {
		router.push(const QuizHistoryUniversesRoute());
  }

  @override
  Future<void> toQuizHistoryMap({required String universeId}) async {
		await router.push(QuizHistoryMapRoute(universeId: universeId));
  }

  @override
  Future<QhFinishResult?> toQuizHistoryGame({required QhAttempt attempt}) {
		return router.push<QhFinishResult>(QuizHistoryGameRoute(attempt: attempt));
  }

  @override
  void backToDashboard() {
		// `navigate` pops each stack back to the matching route (here HomeRoute,
		// under the full-screen pages) and activates the Dashboard tab.
		router.navigate(const HomeRouterRoute(children: [
			HomeRoute(children: [DashboardRouterRoute()]),
		]));
  }

  @override
  void toDuaReader({required int initialDuaId, bool recordProgress = true}) {
		router.push(DuaDetailRoute(
			initialDuaId: initialDuaId,
			recordProgress: recordProgress,
		));
  }

  @override
  void toDailyDua() {
		router.push(DailyDuaRoute());
  }

  @override
  void toQuiz() {
		router.push(QuizRoute());
  }

  @override
  void toPrayerTimes() {
		router.push(PrayerTimesRoute());
  }

  @override
  void toHijriCalendar() {
		router.push(CalendarRoute());
  }

  @override
  void toQiblaFinder() {
		router.push(QiblaFinderRoute());
  }

  @override
  void toZakatCalculator() {
		router.push(ZakatCalculatorRoute());
  }

  @override
  void toStreakReward({required int streakDay}) {
		router.push(RewardStreakRoute(streakDay: streakDay));
  }

  @override
  void toDailyDhikrReward({required int dhikrCompleted, required int ajrEarned}) {
		router.push(RewardDailyDhikrRoute(
			dhikrCompleted: dhikrCompleted,
			ajrEarned: ajrEarned,
		));
  }

  @override
  void toRemindersSettings() {
		router.push(RemindersRoute());
  }

  @override
  void toFavoriteReciterSettings() {
		router.push(FavoriteReciterRoute());
  }

  @override
  void toLanguageSettings() {
		router.push(LanguageRoute());
  }

  @override
  Future<PaywallResult?> toPaywall({required PaywallContext ctx, bool overHome = false, bool fromGate = false}) async {
		final route = PaywallRoute(ctx: ctx.value, fromGate: fromGate);
		if (overHome) {
			await router.replaceAll([HomeRouterRoute(), route]);
			return null;
		}
		return router.push<PaywallResult>(route);
  }

  @override
  Future<void> toPremiumWelcome({String? plan, bool replace = false}) async {
		final route = PremiumWelcomeRoute(plan: plan);
		replace ? await router.replace(route) : await router.push(route);
  }

  @override
  void toManageSubscription() {
		router.push(const ManageSubscriptionRoute());
  }

  @override
  void toFamilyHub({bool openInvite = false, bool replace = false}) {
		final route = FamilyHubRoute(openInvite: openInvite);
		replace ? router.replace(route) : router.push(route);
  }

  @override
  void toFamilyJoin({String? code, String entry = 'typed'}) {
		router.push(FamilyJoinRoute(code: code, entry: entry));
  }

  @override
  Future<String?> toFamilyScan() {
		return router.push<String>(const FamilyScanRoute());
  }
}

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';

/// Remote feature flags (`public.app_config`). Defaults are conservative so a
/// failed fetch never exposes an unfinished feature (§4.14).
class AppConfigState extends Equatable {
  final bool loaded;
  final bool mosquesEnabled;
  final bool mosqueDonationsEnabled;
  final bool mosqueMembershipFeeEnabled;
  final int mosqueBroadcastsPerWeek;

  /// Premium kill switches (docs/v2_premium/00 D11). OFF by default so a
  /// failed fetch never exposes purchase entry points. Paying users keep
  /// access whatever these say (isPremiumProvider ignores them).
  final bool premiumEnabled;
  final bool familyEnabled;
  final bool onboardingPaywallEnabled;

  /// `ReciterType.name` values that stay free (decision O4).
  final List<String> freeReciters;

  /// Quiz History kill switch: when off, the nav bar shows Dhikr again.
  final bool quizHistoryEnabled;

  /// Donations to impact projects (Donate button, tiers, "Give zakat"). ON by
  /// default: they are already live, so a missing row or a failed fetch must
  /// not hide them. The projects stay visible either way.
  final bool impactDonationsEnabled;

  static const defaultFreeReciters = ['alafasy', 'husary', 'minshawi'];

  const AppConfigState({
    this.loaded = false,
    this.mosquesEnabled = true,
    this.mosqueDonationsEnabled = false,
    this.mosqueMembershipFeeEnabled = false,
    this.mosqueBroadcastsPerWeek = 2,
    this.premiumEnabled = false,
    this.familyEnabled = false,
    this.onboardingPaywallEnabled = true,
    this.freeReciters = defaultFreeReciters,
    this.quizHistoryEnabled = false,
    this.impactDonationsEnabled = true,
  });

  AppConfigState copyWith({
    bool? loaded,
    bool? mosquesEnabled,
    bool? mosqueDonationsEnabled,
    bool? mosqueMembershipFeeEnabled,
    int? mosqueBroadcastsPerWeek,
    bool? premiumEnabled,
    bool? familyEnabled,
    bool? onboardingPaywallEnabled,
    List<String>? freeReciters,
    bool? quizHistoryEnabled,
    bool? impactDonationsEnabled,
  }) =>
      AppConfigState(
        loaded: loaded ?? this.loaded,
        mosquesEnabled: mosquesEnabled ?? this.mosquesEnabled,
        mosqueDonationsEnabled: mosqueDonationsEnabled ?? this.mosqueDonationsEnabled,
        mosqueMembershipFeeEnabled: mosqueMembershipFeeEnabled ?? this.mosqueMembershipFeeEnabled,
        mosqueBroadcastsPerWeek: mosqueBroadcastsPerWeek ?? this.mosqueBroadcastsPerWeek,
        premiumEnabled: premiumEnabled ?? this.premiumEnabled,
        familyEnabled: familyEnabled ?? this.familyEnabled,
        onboardingPaywallEnabled: onboardingPaywallEnabled ?? this.onboardingPaywallEnabled,
        freeReciters: freeReciters ?? this.freeReciters,
        quizHistoryEnabled: quizHistoryEnabled ?? this.quizHistoryEnabled,
        impactDonationsEnabled: impactDonationsEnabled ?? this.impactDonationsEnabled,
      );

  @override
  List<Object?> get props => [
        loaded,
        mosquesEnabled,
        mosqueDonationsEnabled,
        mosqueMembershipFeeEnabled,
        mosqueBroadcastsPerWeek,
        premiumEnabled,
        familyEnabled,
        onboardingPaywallEnabled,
        freeReciters,
        quizHistoryEnabled,
        impactDonationsEnabled,
      ];
}

final appConfigProvider = StateNotifierProvider<AppConfigPresenter, AppConfigState>((ref) => AppConfigPresenter());

class AppConfigPresenter extends Presenter<AppConfigState> {
  AppConfigPresenter() : super(const AppConfigState());

  Future<void> load() async {
    try {
      final rows = await supabaseClient.from('app_config').select('key, value');
      final map = {for (final r in rows as List) r['key'] as String: r['value']};
      bool flag(String k, bool d) => map[k] is bool ? map[k] as bool : d;
      state = AppConfigState(
        loaded: true,
        mosquesEnabled: flag('mosques_enabled', true),
        mosqueDonationsEnabled: flag('mosque_donations_enabled', false),
        mosqueMembershipFeeEnabled: flag('mosque_membership_fee_enabled', false),
        mosqueBroadcastsPerWeek: (map['mosque_broadcasts_per_week'] as num?)?.toInt() ?? 2,
        premiumEnabled: flag('premium_enabled', false),
        familyEnabled: flag('family_enabled', false),
        onboardingPaywallEnabled: flag('onboarding_paywall_enabled', true),
        freeReciters: map['free_reciters'] is List
            ? (map['free_reciters'] as List).whereType<String>().toList()
            : AppConfigState.defaultFreeReciters,
        quizHistoryEnabled: flag('quiz_history_enabled', false),
        impactDonationsEnabled: flag('impact_donations_enabled', true),
      );
    } catch (e, st) {
      talker.handle(e, st, 'app_config');
      state = state.copyWith(loaded: true);
    }
  }
}

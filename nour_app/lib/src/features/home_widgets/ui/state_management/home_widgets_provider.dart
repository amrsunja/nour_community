import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/geolocator/geolocator_tools.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/mosques/ui/state_management/my_mosques_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/tools/data/models/prayer_settings_model.dart';
import 'package:nour/src/features/tools/data/prayer_settings_repo.dart';
import 'package:nour/src/features/tools/ui/state_management/prayer_times_provider.dart';

import '../../data/home_widgets_repo.dart';
import '../../data/models/home_widget_snapshot_model.dart';
import '../../domain/prayer_schedule_builder.dart';
import '../../domain/widget_premium_access.dart';

/// Keeps the native home-screen widgets in sync with the app
/// (docs/HOME_WIDGETS_IMPLEMENTATION.md). Its state is the last snapshot
/// written on this device.
final homeWidgetsProvider = StateNotifierProvider<HomeWidgetsPresenter, HomeWidgetSnapshotModel?>((ref) {
  final loader = _SnapshotLoader(ref);
  return HomeWidgetsPresenter(
    repo: ref.read(homeWidgetsRepoProvider),
    load: loader.load,
    signedOut: loader.signedOut,
  );
});

/// Sync triggers (§5.3), alive as long as `App`. Kept apart from the
/// presenter, which `AuthPresenter` reads when the session ends.
final homeWidgetsListenerProvider = Provider<void>((ref) {
  void sync(Object? _, Object? _) => ref.read(homeWidgetsProvider.notifier).schedule();

  ref.listen(authProvider.select((s) => s.isAuthenticated), sync);
  ref.listen(l10nProvider, sync);
  ref.listen(premiumProvider.select((s) => (s.status, s.serverConfirmed, s.fromCache)), sync);
  ref.listen(myMosquesProvider.select((s) => (s.principal?.id, s.prayerDays, s.loadFailed)), sync);
  // Calculation method and location both end in newly computed times.
  ref.listen(prayerTimesProvider.select((s) => (s.settings.method, s.times)), sync);
});

/// A failed sync only logs: widgets must never show an error in the app.
class HomeWidgetsPresenter extends Presenter<HomeWidgetSnapshotModel?> {
  HomeWidgetsPresenter({
    required this.repo,
    required this.load,
    required this.signedOut,
    this.debounce = const Duration(milliseconds: 500),
  }) : super(null);

  final HomeWidgetsRepo repo;

  /// Builds the snapshot to write from the previous one; null = no session,
  /// nothing to sync.
  final Future<HomeWidgetSnapshotModel?> Function(HomeWidgetSnapshotModel? previous) load;

  /// Snapshot of a signed-out device: no prayers, no Premium.
  final HomeWidgetSnapshotModel Function() signedOut;
  final Duration debounce;

  Timer? _debounce;
  bool _started = false;
  bool _running = false;
  bool _again = false;

  /// Redraw even when the snapshot didn't change: after opening the app, a
  /// widget left in the "Open Nour" state or an Android alarm dropped by a
  /// force stop must recover.
  bool _refreshNative = false;

  /// Bumped when the session ends so a sync in progress can't write the
  /// previous user's data back.
  int _generation = 0;

  /// Call once local settings are loaded (the snapshot needs the language).
  void start() {
    _started = true;
    onAppOpened();
  }

  /// Cold start and app resume.
  void onAppOpened() {
    _refreshNative = true;
    schedule();
  }

  /// Debounced sync; safe to call from any trigger.
  void schedule() {
    if (!_started || !repo.isSupported) return;
    _debounce?.cancel();
    _debounce = Timer(debounce, () => unawaited(_run()));
  }

  /// Session ended: nothing of the previous user may stay on the home screen.
  Future<void> clear() async {
    _generation++;
    _debounce?.cancel();
    if (!repo.isSupported) return;
    final snapshot = signedOut();
    state = snapshot;
    (await repo.write(snapshot)).when((_) {}, _log);
    (await repo.refreshNative(snapshot)).when((_) {}, _log);
  }

  Future<void> _run() async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        await _sync();
      } while (_again && mounted);
    } catch (e, st) {
      talker.handle(e, st, 'home_widgets_sync');
    } finally {
      _running = false;
    }
  }

  Future<void> _sync() async {
    final gen = _generation;
    bool stale() => gen != _generation || !mounted;

    final previous = state ?? (await repo.read()).when((s) => s, (_) => null);
    if (stale()) return;
    final next = await load(previous);
    if (next == null || stale()) return;

    // One write a day at least, so the 30-day window keeps moving.
    final unchanged = previous != null &&
        previous.sameContentAs(next) &&
        _sameDay(previous.generatedAt, next.generatedAt);
    if (unchanged && !_refreshNative) {
      state = previous;
      return;
    }

    if (!unchanged) {
      final written = (await repo.write(next)).when((_) => true, (failure) {
        _log(failure);
        return false;
      });
      if (!written || stale()) return;
    }
    state = unchanged ? previous : next;
    _refreshNative = false;
    (await repo.refreshNative(next)).when((_) {}, _log);
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  void _log(Object failure) => talker.warning('home widgets: $failure');

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}

/// Reads the app state and turns it into a snapshot.
class _SnapshotLoader {
  _SnapshotLoader(this.ref);

  final Ref ref;

  AppLocale get _l10n => ref.read(l10nProvider);

  Map<PrayerSlot, String> get _names => {
        PrayerSlot.fajr: _l10n.notifications_prayer_fajr,
        PrayerSlot.dhuhr: _l10n.notifications_prayer_dhuhr,
        PrayerSlot.asr: _l10n.notifications_prayer_asr,
        PrayerSlot.maghrib: _l10n.notifications_prayer_maghrib,
        PrayerSlot.isha: _l10n.notifications_prayer_isha,
      };

  HomeWidgetSnapshotModel signedOut() => _snapshot(premium: WidgetPremiumModel.inactive, prayers: const []);

  Future<HomeWidgetSnapshotModel?> load(HomeWidgetSnapshotModel? previous) async {
    if (!ref.read(authProvider).isAuthenticated) return null;
    final isMosqueAccount = ref.read(profileProvider).profile?.isMosqueAccount ?? false;

    // The user may have changed timezone while the app stayed in memory.
    await IslamicTools.refreshTimezone();
    // Cheap when recently loaded. Mosque accounts have no principal mosque.
    if (!isMosqueAccount) await ref.read(myMosquesProvider.notifier).init();
    final mosques = ref.read(myMosquesProvider);

    final now = DateTime.now();
    final dates = widgetScheduleDates(now);
    final computed = await _computedTimes(dates);
    final names = _names;

    final prayers = keepUnknownPrayers(
      fresh: buildWidgetPrayers(
        dates: dates,
        computedFor: (date) => computed?[date],
        mosqueDayFor: isMosqueAccount ? (_) => null : mosques.effectiveDayFor,
        computedOffsets: PrayerSettingsModel.displayOffsets,
        names: names,
      ),
      previous: previous?.prayers ?? const [],
      mosqueKnown: isMosqueAccount || (mosques.loaded && !mosques.loadFailed),
      locationKnown: computed != null,
      names: names,
      now: now,
    );

    final premium = ref.read(premiumProvider);
    return _snapshot(
      premium: isMosqueAccount
          ? WidgetPremiumModel.inactive
          : resolveWidgetPremium(
              status: premium.status,
              serverConfirmed: premium.serverConfirmed,
              fromCache: premium.fromCache,
              previous: previous?.premium,
            ),
      prayers: prayers,
    );
  }

  /// Null when no location is known. Never opens the location prompt.
  Future<Map<DateTime, DailyPrayerTimes>?> _computedTimes(List<DateTime> dates) async {
    final position = await GeolocatorTools.positionForScheduling(allowPrompt: false);
    if (position == null) return null;
    final settings = (await ref.read(prayerSettingsRepoProvider).getSettings())
        .when((s) => s, (_) => PrayerSettingsModel.initial);
    return {
      for (final date in dates)
        date: await IslamicTools.getPrayerTimesForDate(date: date, position: position, method: settings.method),
    };
  }

  HomeWidgetSnapshotModel _snapshot({
    required WidgetPremiumModel? premium,
    required List<WidgetPrayerModel> prayers,
  }) {
    final l10n = _l10n;
    return HomeWidgetSnapshotModel(
      generatedAt: DateTime.now(),
      locale: l10n.localeName,
      rtl: const {'ar', 'ur'}.contains(l10n.localeName),
      strings: WidgetStringsModel(
        nextPrayer: l10n.dashboard_next_prayer,
        unlockTitle: l10n.home_widget_unlock_title,
        unlockCta: l10n.home_widget_unlock_cta,
        refreshTitle: l10n.home_widget_refresh_title,
        refreshCta: l10n.home_widget_refresh_cta,
      ),
      premium: premium,
      prayers: prayers,
    );
  }
}

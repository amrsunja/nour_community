import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/geolocator/geolocator_tools.dart';
import 'package:nour/src/core/utils/islamic_tools/hijri_strings.dart';
import 'package:nour/src/core/utils/islamic_tools/hijri_tool.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/dhikr/ui/state_management/dhikr_provider.dart';
import 'package:nour/src/features/mosques/ui/state_management/my_mosques_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_access_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/reward_provider.dart';
import 'package:nour/src/features/quran/data/quran_repo.dart';
import 'package:nour/src/features/tools/data/models/prayer_settings_model.dart';
import 'package:nour/src/features/tools/data/prayer_settings_repo.dart';
import 'package:uuid/uuid.dart';

import '../../data/home_widgets_repo.dart';
import '../../data/models/home_widget_sections_model.dart';
import '../../data/models/home_widget_snapshot_model.dart';
import '../../domain/ayah_schedule_builder.dart';
import '../../domain/prayer_schedule_builder.dart';
import '../../domain/tasbih_section_builder.dart';
import '../../domain/widget_premium_access.dart';

/// Reads the app state and turns it into a snapshot. A section whose source is
/// loading or failed keeps its previous value (§5.4 of the base guide).
class HomeWidgetsSnapshotLoader {
  HomeWidgetsSnapshotLoader({required this.ref, required this.repo, required this.onDownloaded});

  final Ref ref;
  final HomeWidgetsRepo repo;

  /// A download finished: the snapshot can be completed. Downloads never delay
  /// a sync.
  final void Function() onDownloaded;

  /// Transliterations downloaded since launch, by edition then surah.
  final _transliterations = <String, Map<int, Map<int, String>>>{};

  /// Running or failed since the app was opened: not tried again until then.
  final _attempted = <String>{};
  String? _savedLogo;

  AppLocale get _l10n => ref.read(l10nProvider);

  Map<PrayerSlot, String> get _names => {
        PrayerSlot.fajr: _l10n.notifications_prayer_fajr,
        PrayerSlot.dhuhr: _l10n.notifications_prayer_dhuhr,
        PrayerSlot.asr: _l10n.notifications_prayer_asr,
        PrayerSlot.maghrib: _l10n.notifications_prayer_maghrib,
        PrayerSlot.isha: _l10n.notifications_prayer_isha,
      };

  HomeWidgetSnapshotModel signedOut() {
    _savedLogo = null;
    _attempted.clear();
    return _snapshot(premium: WidgetPremiumModel.inactive, prayers: const []);
  }

  /// The counts may be of yesterday or older than those of another device.
  Future<void> onAppOpened() async {
    _attempted.clear();
    if (!ref.read(authProvider).isAuthenticated || !ref.read(premiumProvider).status.isPremium) return;
    // Home loads everything on a cold start.
    if (ref.read(dhikrProvider).dhikrs.isEmpty) return;
    await ref.read(dhikrProvider.notifier).refreshProgress();
  }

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
    // A few more days: the last one also needs its coming Friday.
    final computed = await _computedTimes(widgetScheduleDates(now, days: widgetScheduleDays + 6));
    final mosqueKnown = isMosqueAccount || (mosques.loaded && !mosques.loadFailed);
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
      mosqueKnown: mosqueKnown,
      locationKnown: computed != null,
      names: names,
      now: now,
    );

    final premiumState = ref.read(premiumProvider);
    final premium = isMosqueAccount
        ? WidgetPremiumModel.inactive
        : resolveWidgetPremium(
            status: premiumState.status,
            serverConfirmed: premiumState.serverConfirmed,
            fromCache: premiumState.fromCache,
            previous: previous?.premium,
          );
    // Personal sections exist only while Premium is active: a locked widget
    // needs none of them.
    if (premium == null || !premium.active) {
      if (previous?.mosque?.logoFile != null) unawaited(repo.deleteLogo());
      _savedLogo = null;
      return _snapshot(premium: premium, prayers: prayers);
    }

    final lang = _l10n.localeName;
    await initializeDateFormatting(lang);
    return _snapshot(
      premium: premium,
      prayers: prayers,
      mosque: mosqueKnown ? _mosque(previous?.mosque) : previous?.mosque,
      days: buildWidgetDays(
        dates: dates,
        prayers: prayers,
        computedFor: (date) => computed?[date],
        mosqueDayFor: mosques.effectiveDayFor,
        dateLabel: (date) => _dateLabel(date, lang),
        previous: previous?.days ?? const [],
        mosqueKnown: mosqueKnown,
        locationKnown: computed != null,
      ),
      // Another language may use another transliteration.
      ayahs: _ayahs(now, previous?.locale == lang ? previous!.ayahs : const []),
      tasbih: await _tasbih(now, previous?.tasbih),
      streak: _streak(now, previous?.streak),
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

  /// "Sun, 18 Safar": the Hijri day changes at midnight, like in the app.
  String _dateLabel(DateTime date, String lang) {
    final hijri = HijriTool.fromGregorian(date);
    return '${DateFormat.E(lang).format(date)}, ${hijri.day} ${HijriStrings.monthName(hijri.month, lang)}';
  }

  WidgetMosqueModel? _mosque(WidgetMosqueModel? previous) {
    final mosque = ref.read(myMosquesProvider).principal;
    final url = mosque?.logoUrl;
    if (mosque == null || url == null || url.isEmpty) {
      if (previous?.logoFile != null) unawaited(repo.deleteLogo());
      _savedLogo = null;
      return mosque == null ? null : WidgetMosqueModel(name: mosque.name);
    }
    // The name follows the url: a new logo is a new file.
    final file = 'mosque_logo_${const Uuid().v5(Namespace.url.value, url)}.png';
    final ready = _savedLogo == file || previous?.logoFile == file;
    if (!ready && _attempted.add(file)) {
      unawaited(repo.fetchLogo(url: url, name: file).then((res) => res.when((_) {
            _savedLogo = file;
            onDownloaded();
          }, (failure) => talker.warning('home widgets logo: $failure'))));
    }
    return WidgetMosqueModel(name: mosque.name, logoFile: ready ? file : null);
  }

  List<WidgetAyahModel> _ayahs(DateTime now, List<WidgetAyahModel> previous) {
    final lang = _l10n.localeName;
    final ayahs = buildWidgetAyahs(
      now: now,
      langCode: lang,
      rtl: _isRtl(lang),
      reciter: ref.read(playbackReciterProvider),
      previous: previous,
    );
    final edition = QuranTool.transliterationEditionForLanguage(lang);
    if (edition == null) return ayahs;

    final downloaded = _transliterations[edition] ?? const {};
    final completed = [
      for (final a in ayahs) a.transliteration == null ? a.withTransliteration(downloaded[a.surah]?[a.ayah]) : a,
    ];
    for (final surah in missingTransliterationSurahs(completed)) {
      if (downloaded.containsKey(surah) || !_attempted.add('$edition/$surah')) continue;
      unawaited(ref.read(quranRepoProvider).getSurahTransliteration(surah, edition: edition).then((res) => res.when(
            (verses) {
              (_transliterations[edition] ??= {})[surah] = verses;
              onDownloaded();
            },
            (failure) => talker.warning('home widgets transliteration: $failure'),
          )));
    }
    return completed;
  }

  Future<WidgetTasbihModel?> _tasbih(DateTime now, WidgetTasbihModel? previous) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return previous;
    final session = (await repo.sessionFor(userId)).when((s) => s, (_) => null);
    if (session == null) return previous;

    final state = ref.read(dhikrProvider);
    final today = widgetDate(now);
    final loaded = state.progressDay != null && widgetDate(state.progressDay!) == today;
    return buildTasbihSection(
      dhikrs: state.dhikrs,
      counts: loaded ? {for (final p in state.progressByDhikrId.values) p.dhikrId: p.currentCount} : null,
      today: today,
      session: session,
      langCode: _l10n.localeName,
      ofLabel: _l10n.home_widget_of_target,
      previous: previous,
    );
  }

  /// What isn't loaded keeps its previous value: 0 is never written by default.
  WidgetStreakModel? _streak(DateTime now, WidgetStreakModel? previous) {
    final profile = ref.read(profileProvider).profile;
    if (profile == null) return previous;
    final last = profile.lastStreakDate;
    final completed = ref.read(rewardProvider).completedDays;
    final monday = widgetDate(DateTime(now.year, now.month, now.day - now.weekday + 1));
    return WidgetStreakModel(
      days: profile.streakDays,
      lastCounted: last == null ? null : widgetDate(last),
      completed: completed == null
          ? previous?.completed ?? const []
          : (completed.map(widgetDate).where((d) => d.compareTo(monday) >= 0).toList()..sort()),
      label: _l10n.home_widget_streak_days(profile.streakDays),
      labelZero: _l10n.home_widget_streak_days(0),
    );
  }

  static bool _isRtl(String lang) => const {'ar', 'ur'}.contains(lang);

  HomeWidgetSnapshotModel _snapshot({
    required WidgetPremiumModel? premium,
    required List<WidgetPrayerModel> prayers,
    WidgetMosqueModel? mosque,
    List<WidgetDayModel> days = const [],
    List<WidgetAyahModel> ayahs = const [],
    WidgetTasbihModel? tasbih,
    WidgetStreakModel? streak,
  }) {
    final l10n = _l10n;
    return HomeWidgetSnapshotModel(
      generatedAt: DateTime.now(),
      locale: l10n.localeName,
      rtl: _isRtl(l10n.localeName),
      strings: _strings(l10n),
      premium: premium,
      prayers: prayers,
      mosque: mosque,
      days: days,
      ayahs: ayahs,
      tasbih: tasbih,
      streak: streak,
    );
  }

  static WidgetStringsModel _strings(AppLocale l10n) => WidgetStringsModel(
        {
          WidgetText.nextPrayer: l10n.dashboard_next_prayer,
          WidgetText.sunrise: l10n.prayer_times_chourouk,
          WidgetText.jumua: l10n.prayer_times_jumua,
          WidgetText.ayahTitle: l10n.home_widget_ayah_title,
          WidgetText.readAyah: l10n.home_widget_read_ayah,
          WidgetText.tasbihTitle: l10n.home_widget_tasbih_title,
          WidgetText.streakTitle: l10n.home_widget_streak_title,
          WidgetText.weekTitle: l10n.home_widget_week_title,
          WidgetText.mashallah: l10n.home_widget_mashallah,
          WidgetText.relight: l10n.home_widget_relight,
          WidgetText.unlockTitle: l10n.home_widget_unlock_title,
          WidgetText.unlockCta: l10n.home_widget_unlock_cta,
          WidgetText.refreshTitle: l10n.home_widget_refresh_title,
          WidgetText.refreshOtherTitle: l10n.home_widget_refresh_other_title,
          WidgetText.refreshCta: l10n.home_widget_refresh_cta,
          WidgetText.addOne: l10n.home_widget_add_one,
          WidgetText.nextDhikr: l10n.home_widget_next_dhikr,
          WidgetText.playAyah: l10n.home_widget_play_ayah,
          WidgetText.pauseAyah: l10n.home_widget_pause_ayah,
          WidgetText.audioUnavailable: l10n.home_widget_audio_unavailable,
          WidgetText.showTranslation: l10n.home_widget_show_translation,
          WidgetText.showTransliteration: l10n.home_widget_show_transliteration,
          WidgetText.dayDone: l10n.home_widget_day_done,
          WidgetText.dayMissed: l10n.home_widget_day_missed,
          WidgetText.dayToday: l10n.home_widget_day_today,
          WidgetText.dayUpcoming: l10n.home_widget_day_upcoming,
        },
        dayLetters: [
          l10n.common_monday_tag,
          l10n.common_tuesday_tag,
          l10n.common_wednesday_tag,
          l10n.common_thursday_tag,
          l10n.common_friday_tag,
          l10n.common_saturday_tag,
          l10n.common_sunday_tag,
        ],
        dayNames: _dayNames(l10n.localeName),
      );

  /// Monday → Sunday. 2024-01-01 was a Monday.
  static List<String> _dayNames(String lang) {
    try {
      return [for (var i = 1; i <= 7; i++) DateFormat.EEEE(lang).format(DateTime(2024, 1, i))];
    } catch (_) {
      return const []; // Date symbols not loaded (signed out before any sync).
    }
  }
}

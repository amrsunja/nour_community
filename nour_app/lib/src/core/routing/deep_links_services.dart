import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/routing/navigation_services_provider.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/family/domain/pending_family_invite.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';

import 'deep_link_target.dart';

export 'deep_link_target.dart' show DeepLinkSource;

final deepLinksServicesProvider = Provider((ref) => DeepLinksServices(ref));

/// THE entry point for every link (docs/v2_premium/06 §2.1): OS links, FCM
/// push taps, local notification taps, home widgets, QR scans and in-app
/// links all go through [open]. Links are parsed into a [DeepLinkTarget]
/// (allow-listed hosts + paths only) and opened through `NavigationServices`.
///
/// Rules:
/// * A link never runs a state-changing action: it only opens a screen and
///   the user confirms there (e.g. the family Join button).
/// * Until the session is authenticated AND the worshipper onboarding is
///   completed, the latest link is queued and replayed by [flushPending].
///   Exception: `/f/{code}` is stored as a `PendingFamilyInvite` instead
///   (05 §6.4) and resumed by [resumePendingFamilyInvite].
/// * Mosque accounts keep their own routing (admin shell / review page).
class DeepLinksServices {
  DeepLinksServices(this.ref);

  final Ref ref;

  /// Latest link received before the session was ready.
  ({DeepLinkTarget target, DeepLinkSource source})? _pending;

  /// Opens [uri]. Links that aren't ours (other hosts / schemes, the
  /// `nour://stripe-redirect` handled by flutter_stripe, OAuth callbacks…)
  /// are ignored silently.
  Future<void> open(Uri uri, {DeepLinkSource source = DeepLinkSource.inApp}) async {
    final target = DeepLinkTarget.parse(uri);
    if (target == null) return;
    await _open(target, source);
  }

  /// [open] for string payloads (push `data.link`, notification payloads,
  /// stored notification rows).
  Future<void> openString(String? link, {DeepLinkSource source = DeepLinkSource.inApp}) async {
    final target = DeepLinkTarget.parseString(link);
    if (target == null) return;
    await _open(target, source);
  }

  /// Authenticated, profile loaded, and onboarding completed (mosque
  /// accounts have no worshipper onboarding).
  bool get isReady {
    if (!ref.read(authProvider).isAuthenticated) return false;
    final profile = ref.read(profileProvider).profile;
    if (profile == null) return false;
    return profile.isMosqueAccount || profile.onboardingCompleted;
  }

  /// Replays the queued link once the session is ready. Called by `RootPage`
  /// after the auth bootstrap, and must be called again at the end of the
  /// worshipper onboarding. No-op (link kept) while not ready.
  Future<void> flushPending() async {
    if (!isReady) return;
    final pending = _pending;
    _pending = null;
    if (pending != null) await _navigate(pending.target, pending.source);
  }

  /// Opens the join preview for a stored `PendingFamilyInvite` when the
  /// session is a linked (non-anonymous) worshipper with onboarding done.
  /// Anonymous sessions keep it pending: the account link happens on the
  /// join page / at the end of onboarding (05 §6.4).
  Future<void> resumePendingFamilyInvite() async {
    if (!isReady) return;
    if (ref.read(profileProvider).profile?.isMosqueAccount ?? true) return;
    if (ref.read(authSessionProvider).isAnonymous) return;
    final store = ref.read(pendingFamilyInviteProvider);
    final invite = await store.consume();
    if (invite == null) return;
    ref.read(navigationServicesProvider).toFamilyJoin(code: invite.code, entry: 'link');
  }

  Future<void> _open(DeepLinkTarget target, DeepLinkSource source) async {
    if (isReady) {
      await _navigate(target, source);
      return;
    }
    if (target is FamilyJoinTarget) {
      // Survives the Welcome → onboarding → account link round trip.
      await ref.read(pendingFamilyInviteProvider).save(target.code);
      return;
    }
    _pending = (target: target, source: source);
  }

  Future<void> _navigate(DeepLinkTarget target, DeepLinkSource source) async {
    final nav = ref.read(navigationServicesProvider);
    final profile = ref.read(profileProvider).profile;

    unawaited(ref.read(analyticsRepoProvider).trackDeepLinkOpened(
          target: target.analyticsName,
          source: source.value,
        ));

    // Mosque accounts have no worshipper navigation stack.
    if (profile?.isMosqueAccount ?? false) {
      switch (target) {
        case MosqueAdminTarget() || MosqueProfileTarget() || MosqueCampaignTarget():
          nav.toMosqueAdminOrReview();
        default:
          talker.info('deeplink ignored for mosque account: ${target.analyticsName}');
      }
      return;
    }

    switch (target) {
      case HomeTarget():
        nav.navigateToHome();

      // ── Home-screen widgets ─────────────────────────────────────────────
      case WidgetTarget(:final kind):
        kind == 'prayer' ? nav.toPrayerTimes() : nav.navigateToHome();

      case UnknownTarget(:final path):
        talker.info('deeplink_unhandled ${_redact(path)}');
        nav.navigateToHome();

      // ── Family ──────────────────────────────────────────────────────────
      case FamilyJoinTarget(:final code):
        if (ref.read(authSessionProvider).isAnonymous) {
          // Kept until the account link done from the join page succeeds.
          await ref.read(pendingFamilyInviteProvider).save(code);
        } else {
          await ref.read(pendingFamilyInviteProvider).clear();
        }
        nav.toFamilyJoin(code: code, entry: 'link');

      case InvalidFamilyInviteTarget():
        nav.navigateToHome();
        final l10n = ref.read(l10nProvider);
        ref.read(appEventProvider).send(ShowInfoMessageEvent(l10n.deeplink_invite_invalid));

      case FamilyHubTarget():
        nav.toFamilyHub();

      // ── Premium ─────────────────────────────────────────────────────────
      case PaywallTarget(:final ctx):
        // Ignored for Premium users. When the store can't sell yet
        // (!canSellPremiumProvider) the paywall itself shows "Coming soon".
        if (ref.read(isPremiumProvider)) return;
        unawaited(nav.toPaywall(ctx: ctx));

      // ── Mosques ─────────────────────────────────────────────────────────
      case MosqueAdminTarget():
        // Worshipper accounts have no admin area.
        return;

      case MosqueProfileTarget(:final mosqueId, :final tab, :final postId):
        nav.toMosqueProfile(mosqueId: mosqueId, tab: tab, postId: postId);

      case MosqueCampaignTarget(:final mosqueId, :final campaignId):
        nav.toMosqueCampaign(mosqueId: mosqueId, campaignId: campaignId);

      // ── Content (shared links). recordProgress: false, like favorites —
      // a shared link must not move the user's reading position.
      case SurahTarget(:final surah):
        nav.toSurahDetail(surahNumber: surah);

      case AyahTarget(:final surah, :final ayah):
        nav.toAyahReader(surahNumber: surah, initialAyah: ayah, recordProgress: false);

      case HadithCollectionTarget(:final collectionId):
        nav.toHadithCollectionDetail(collectionId: collectionId);

      case HadithTarget(:final collectionId, :final hadithId):
        nav.toHadithReader(collectionId: collectionId, initialHadithId: hadithId, recordProgress: false);

      case DuaTarget(:final duaId):
        nav.toDuaReader(initialDuaId: duaId, recordProgress: false);

      case AdhkarTarget(:final subcategoryId, :final adhkarId):
        nav.toAdhkarDetail(subcategoryId: subcategoryId, initialAdhkarId: adhkarId);

      case DhikrTarget(:final dhikrId):
        nav.toDhikr(selectedId: dhikrId);

      case ProjectTarget(:final projectId):
        nav.toImpactProjectDetail(projectId: projectId);

      case DuaWallTarget(:final mine):
        mine ? nav.toDuaWallMine() : nav.toDuaWall();

      // ── Tools ───────────────────────────────────────────────────────────
      case ToolTarget(:final tool):
        switch (tool) {
          case DeepLinkTool.prayerTimes:
            nav.toPrayerTimes();
          case DeepLinkTool.qiblaFinder:
            nav.toQiblaFinder();
          case DeepLinkTool.hijriCalendar:
            nav.toHijriCalendar();
          case DeepLinkTool.zakatCalculator:
            nav.toZakatCalculator();
          case DeepLinkTool.dhikrsList:
            nav.toDhikrsList();
          case DeepLinkTool.adhkarsList:
            nav.toAdhkarsList();
          case DeepLinkTool.quiz:
            nav.toQuiz();
          case DeepLinkTool.dailyAyah:
            nav.toDailyAyah();
          case DeepLinkTool.dailyDua:
            nav.toDailyDua();
          case DeepLinkTool.duaLibrary:
            nav.toDuaLibrary();
        }
    }
  }

  /// Path only (never the query), and never an invite code.
  static String _redact(String path) {
    final segs = path.split('/').where((s) => s.isNotEmpty).toList();
    if (segs.isEmpty) return '/';
    final head = segs.first.toLowerCase();
    if (head == 'f' || head == 'family') return '/$head/…';
    return path.length > 120 ? '${path.substring(0, 120)}…' : path;
  }
}

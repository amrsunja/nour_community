import 'package:equatable/equatable.dart';
import 'package:nour/src/core/routing/route_paths.dart';
import 'package:nour/src/features/family/domain/family_code.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';

/// Where a link came from (docs/v2_premium/06 §2.1). Only used for analytics
/// and logs — never changes what a link is allowed to do.
enum DeepLinkSource {
  os('os'),
  push('push'),
  localNotification('local_notification'),
  widget('widget'),
  qr('qr'),
  inApp('in_app');

  const DeepLinkSource(this.value);

  /// Stable analytics value.
  final String value;
}

/// Tool / list pages reachable from notifications, widgets and links.
enum DeepLinkTool {
  prayerTimes('prayer_times'),
  qiblaFinder('qibla_finder'),
  hijriCalendar('hijri_calendar'),
  zakatCalculator('zakat_calculator'),
  dhikrsList('dhikrs_list'),
  adhkarsList('adhkars_list'),
  quiz('quiz'),
  dailyAyah('daily_ayah'),
  dailyDua('daily_dua'),
  duaLibrary('dua_library');

  const DeepLinkTool(this.value);

  final String value;
}

/// A link parsed into something the app knows how to open
/// (docs/v2_premium/06 §2.3). Links are untrusted input (R4.6): [parse] only
/// recognises an allow-list of hosts and paths, validates every id / code,
/// and never carries anything that would trigger an action by itself.
///
/// `null` from [parse] = not our link (other host / scheme, Stripe redirect…):
/// ignore it. [UnknownTarget] = our host but an unknown path: go Home.
sealed class DeepLinkTarget extends Equatable {
  const DeepLinkTarget();

  /// Canonical web hosts (universal links / verified app links).
  static const hosts = {'nour-community.com', 'www.nour-community.com'};

  /// Legacy custom scheme, kept only for old push payloads.
  static const legacyScheme = 'nour';

  /// `nour://<host>` values still accepted (06 §2.1 rule 2). Everything else
  /// on the custom scheme — `nour://stripe-redirect` in particular, which
  /// `flutter_stripe` handles natively — is ignored.
  static const legacyHosts = {'mosque', 'mosque-admin'};

  /// Stable, PII-free name for analytics (`deeplink_opened.target`).
  String get analyticsName;

  /// `/f/{code}` is the only target that is stored (as a
  /// `PendingFamilyInvite`) instead of queued when the session isn't ready.
  bool get isFamilyInvite => false;

  @override
  List<Object?> get props => const [];

  static DeepLinkTarget? parse(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();
    final List<String> segments;

    if (scheme == 'https' || scheme == 'http') {
      if (!hosts.contains(host)) return null;
      if (uri.userInfo.isNotEmpty) return null;
      segments = _segments(uri.pathSegments);
    } else if (scheme == legacyScheme) {
      if (!legacyHosts.contains(host)) return null;
      // nour://mosque/12 → host = 'mosque', path = '/12'.
      segments = [host, ..._segments(uri.pathSegments)];
    } else {
      return null;
    }

    return _fromSegments(segments, uri.queryParameters);
  }

  /// Convenience for string payloads (push `data.link`, notification payloads).
  static DeepLinkTarget? parseString(String? link) {
    final value = link?.trim() ?? '';
    if (value.isEmpty || value.length > 2048) return null;
    final uri = Uri.tryParse(value);
    return uri == null ? null : parse(uri);
  }

  static List<String> _segments(List<String> raw) =>
      raw.where((s) => s.isNotEmpty).toList(growable: false);

  static DeepLinkTarget _fromSegments(List<String> segs, Map<String, String> query) {
    if (segs.isEmpty) return const HomeTarget();

    final head = segs.first.toLowerCase();
    final n = segs.length;
    final unknown = UnknownTarget('/${segs.join('/')}');

    switch (head) {
      // ── Family (05 §6.2) ────────────────────────────────────────────────
      case 'f':
        if (n != 2) return unknown;
        final code = FamilyCode.parse(segs[1]);
        return code == null ? const InvalidFamilyInviteTarget() : FamilyJoinTarget(code);

      case RoutePaths.familyHub: // family, family/join?code=
        if (n == 1) return const FamilyHubTarget();
        if (n == 2 && segs[1].toLowerCase() == 'join') {
          final code = FamilyCode.parse(query['code']);
          return code == null ? const InvalidFamilyInviteTarget() : FamilyJoinTarget(code);
        }
        return unknown;

      // ── Premium (04) ────────────────────────────────────────────────────
      case RoutePaths.paywall: // premium?ctx=
        if (n != 1) return unknown;
        return PaywallTarget(PaywallContext.fromValue(query['ctx']));

      // ── Mosques (existing behaviour) ────────────────────────────────────
      case RoutePaths.mosqueAdmin:
        return const MosqueAdminTarget();

      case 'mosque':
        if (n < 2) return unknown;
        final mosqueId = _id(segs[1]);
        if (mosqueId == null) return unknown;
        if (n >= 4 && segs[2] == 'campaign') {
          final cid = _id(segs[3]);
          if (cid != null) return MosqueCampaignTarget(mosqueId: mosqueId, campaignId: cid);
        }
        if (n >= 4 && segs[2] == 'post') {
          return MosqueProfileTarget(mosqueId: mosqueId, tab: 'news', postId: _id(segs[3]));
        }
        return MosqueProfileTarget(
          mosqueId: mosqueId,
          tab: _tab(n >= 3 ? segs[2] : query['tab']),
        );

      // ── Quran ───────────────────────────────────────────────────────────
      case 'surah': // surah/{n}, surah/{n}/ayah/{a}
        final surah = _id(n >= 2 ? segs[1] : null);
        if (surah == null || surah > 114) return unknown;
        if (n == 2) return SurahTarget(surah);
        if (n == 4 && segs[2] == 'ayah') {
          final ayah = _id(segs[3]);
          if (ayah == null || ayah > 286) return unknown;
          return AyahTarget(surah: surah, ayah: ayah);
        }
        return unknown;

      case RoutePaths.dailyAyah:
        return n == 1 ? const ToolTarget(DeepLinkTool.dailyAyah) : unknown;

      // ── Hadith ──────────────────────────────────────────────────────────
      case 'hadith': // hadith/{collectionId}/{hadithId}
        if (n != 3) return unknown;
        final c = _id(segs[1]);
        final h = _id(segs[2]);
        if (c == null || h == null) return unknown;
        return HadithTarget(collectionId: c, hadithId: h);

      case 'hadith-collection': // hadith-collection/{id}
        final c = _id(n == 2 ? segs[1] : null);
        return c == null ? unknown : HadithCollectionTarget(c);

      // ── Dua ─────────────────────────────────────────────────────────────
      case 'dua': // dua/{id}
        final id = _id(n == 2 ? segs[1] : null);
        return id == null ? unknown : DuaTarget(id);

      case RoutePaths.duaLibrary:
        return n == 1 ? const ToolTarget(DeepLinkTool.duaLibrary) : unknown;

      case RoutePaths.dailyDua:
        return n == 1 ? const ToolTarget(DeepLinkTool.dailyDua) : unknown;

      // ── Dua Wall ────────────────────────────────────────────────────────
      case RoutePaths.duaWall: // dua-wall, dua-wall/mine (Ameen push)
        if (n == 1) return const DuaWallTarget();
        if (n == 2 && segs[1].toLowerCase() == 'mine') return const DuaWallTarget(mine: true);
        return unknown;

      // ── Adhkar / Dhikr ──────────────────────────────────────────────────
      case 'adhkar': // adhkar/{subcategoryId}?adhkarId=
        final id = _id(n == 2 ? segs[1] : null);
        if (id == null) return unknown;
        return AdhkarTarget(subcategoryId: id, adhkarId: _id(query['adhkarId']));

      case RoutePaths.adhkarsList:
        return n == 1 ? const ToolTarget(DeepLinkTool.adhkarsList) : unknown;

      case RoutePaths.dhikrsList: // dhikrs
        return n == 1 ? const ToolTarget(DeepLinkTool.dhikrsList) : unknown;

      case RoutePaths.dhikr: // dhikr (alias of the list), dhikr/{id}
        if (n == 1) return const ToolTarget(DeepLinkTool.dhikrsList);
        final id = _id(n == 2 ? segs[1] : null);
        return id == null ? unknown : DhikrTarget(id);

      // ── Impact ──────────────────────────────────────────────────────────
      case 'project': // project/{id}
        final id = _id(n == 2 ? segs[1] : null);
        return id == null ? unknown : ProjectTarget(id);

      // ── Tools ───────────────────────────────────────────────────────────
      case RoutePaths.prayerTimes:
        return n == 1 ? const ToolTarget(DeepLinkTool.prayerTimes) : unknown;
      case RoutePaths.qiblaFinder:
      case 'qibla':
        return n == 1 ? const ToolTarget(DeepLinkTool.qiblaFinder) : unknown;
      case RoutePaths.hijriCalendar:
        return n == 1 ? const ToolTarget(DeepLinkTool.hijriCalendar) : unknown;
      case RoutePaths.zakatCalculator:
        return n == 1 ? const ToolTarget(DeepLinkTool.zakatCalculator) : unknown;
      case RoutePaths.quiz:
        return n == 1 ? const ToolTarget(DeepLinkTool.quiz) : unknown;

      // ── Home-screen widgets (reserved for the widgets project) ──────────
      case 'widget':
        if (n != 2) return unknown;
        final kind = segs[1].toLowerCase();
        return _slug.hasMatch(kind) ? WidgetTarget(kind) : unknown;

      default:
        return unknown;
    }
  }

  static final _slug = RegExp(r'^[a-z0-9_-]{1,32}$');

  /// Strictly positive int id, else null (`0`, `-1`, `12abc`, overflow…).
  static int? _id(String? raw) {
    if (raw == null || raw.isEmpty || raw.length > 9) return null;
    if (!RegExp(r'^[0-9]+$').hasMatch(raw)) return null;
    final v = int.tryParse(raw);
    return (v == null || v <= 0) ? null : v;
  }

  /// Mosque profile tab slug (the page itself maps it to a `MosqueTab`).
  static String? _tab(String? raw) {
    if (raw == null) return null;
    final v = raw.toLowerCase();
    return _slug.hasMatch(v) ? v : null;
  }
}

// ── Generic ────────────────────────────────────────────────────────────────

class HomeTarget extends DeepLinkTarget {
  const HomeTarget();
  @override
  String get analyticsName => 'home';
}

/// Allowed host, unknown path → Home + `deeplink_unhandled {path}`.
class UnknownTarget extends DeepLinkTarget {
  const UnknownTarget(this.path);

  /// Path only — the query is never kept (it may contain codes / PII).
  final String path;

  @override
  String get analyticsName => 'unknown';
  @override
  List<Object?> get props => [path];
}

/// `/widget/{kind}` — reserved for the native widgets project. Opens Home
/// until then.
class WidgetTarget extends DeepLinkTarget {
  const WidgetTarget(this.kind);
  final String kind;
  @override
  String get analyticsName => 'widget';
  @override
  List<Object?> get props => [kind];
}

// ── Family ─────────────────────────────────────────────────────────────────

/// `/f/{code}` and `/family/join?code=`. [code] is already normalized and
/// valid. Opens the join preview; joining needs an explicit tap there.
class FamilyJoinTarget extends DeepLinkTarget {
  const FamilyJoinTarget(this.code);
  final String code;
  @override
  String get analyticsName => 'family_join';
  @override
  bool get isFamilyInvite => true;
  @override
  List<Object?> get props => [code];
}

/// An invite link whose code fails [FamilyCode.isValid] → Home + toast.
class InvalidFamilyInviteTarget extends DeepLinkTarget {
  const InvalidFamilyInviteTarget();
  @override
  String get analyticsName => 'family_join_invalid';
}

class FamilyHubTarget extends DeepLinkTarget {
  const FamilyHubTarget();
  @override
  String get analyticsName => 'family_hub';
}

// ── Dua Wall ───────────────────────────────────────────────────────────────

class DuaWallTarget extends DeepLinkTarget {
  const DuaWallTarget({this.mine = false});

  /// `true` → "My duas" (target of the Ameen push).
  final bool mine;
  @override
  String get analyticsName => mine ? 'dua_wall_mine' : 'dua_wall';
  @override
  List<Object?> get props => [mine];
}

// ── Premium ────────────────────────────────────────────────────────────────

class PaywallTarget extends DeepLinkTarget {
  const PaywallTarget(this.ctx);
  final PaywallContext ctx;
  @override
  String get analyticsName => 'paywall';
  @override
  List<Object?> get props => [ctx];
}

// ── Mosques ────────────────────────────────────────────────────────────────

class MosqueProfileTarget extends DeepLinkTarget {
  const MosqueProfileTarget({required this.mosqueId, this.tab, this.postId});
  final int mosqueId;
  final String? tab;
  final int? postId;
  @override
  String get analyticsName => 'mosque_profile';
  @override
  List<Object?> get props => [mosqueId, tab, postId];
}

class MosqueCampaignTarget extends DeepLinkTarget {
  const MosqueCampaignTarget({required this.mosqueId, required this.campaignId});
  final int mosqueId;
  final int campaignId;
  @override
  String get analyticsName => 'mosque_campaign';
  @override
  List<Object?> get props => [mosqueId, campaignId];
}

class MosqueAdminTarget extends DeepLinkTarget {
  const MosqueAdminTarget();
  @override
  String get analyticsName => 'mosque_admin';
}

// ── Content (ShareServices links) ──────────────────────────────────────────

class SurahTarget extends DeepLinkTarget {
  const SurahTarget(this.surah);
  final int surah;
  @override
  String get analyticsName => 'surah';
  @override
  List<Object?> get props => [surah];
}

class AyahTarget extends DeepLinkTarget {
  const AyahTarget({required this.surah, required this.ayah});
  final int surah;
  final int ayah;
  @override
  String get analyticsName => 'ayah';
  @override
  List<Object?> get props => [surah, ayah];
}

class HadithCollectionTarget extends DeepLinkTarget {
  const HadithCollectionTarget(this.collectionId);
  final int collectionId;
  @override
  String get analyticsName => 'hadith_collection';
  @override
  List<Object?> get props => [collectionId];
}

class HadithTarget extends DeepLinkTarget {
  const HadithTarget({required this.collectionId, required this.hadithId});
  final int collectionId;
  final int hadithId;
  @override
  String get analyticsName => 'hadith';
  @override
  List<Object?> get props => [collectionId, hadithId];
}

class DuaTarget extends DeepLinkTarget {
  const DuaTarget(this.duaId);
  final int duaId;
  @override
  String get analyticsName => 'dua';
  @override
  List<Object?> get props => [duaId];
}

class AdhkarTarget extends DeepLinkTarget {
  const AdhkarTarget({required this.subcategoryId, this.adhkarId});
  final int subcategoryId;
  final int? adhkarId;
  @override
  String get analyticsName => 'adhkar';
  @override
  List<Object?> get props => [subcategoryId, adhkarId];
}

class DhikrTarget extends DeepLinkTarget {
  const DhikrTarget(this.dhikrId);
  final int dhikrId;
  @override
  String get analyticsName => 'dhikr';
  @override
  List<Object?> get props => [dhikrId];
}

class ProjectTarget extends DeepLinkTarget {
  const ProjectTarget(this.projectId);
  final int projectId;
  @override
  String get analyticsName => 'project';
  @override
  List<Object?> get props => [projectId];
}

// ── Tools ──────────────────────────────────────────────────────────────────

class ToolTarget extends DeepLinkTarget {
  const ToolTarget(this.tool);
  final DeepLinkTool tool;
  @override
  String get analyticsName => tool.value;
  @override
  List<Object?> get props => [tool];
}

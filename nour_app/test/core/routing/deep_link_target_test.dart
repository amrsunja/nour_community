import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/routing/deep_link_target.dart';
import 'package:nour/src/core/routing/route_paths.dart';
import 'package:nour/src/core/utils/share_services.dart';
import 'package:nour/src/features/family/domain/family_code.dart';
import 'package:nour/src/features/premium/domain/premium_features.dart';

DeepLinkTarget? p(String link) => DeepLinkTarget.parseString(link);

const web = 'https://nour-community.com';

void main() {
  group('hosts and schemes', () {
    test('canonical, www and http hosts are accepted', () {
      expect(p('$web/prayer-times'), const ToolTarget(DeepLinkTool.prayerTimes));
      expect(p('https://www.nour-community.com/prayer-times'), const ToolTarget(DeepLinkTool.prayerTimes));
      expect(p('http://nour-community.com/prayer-times'), const ToolTarget(DeepLinkTool.prayerTimes));
      expect(p('HTTPS://NOUR-COMMUNITY.COM/prayer-times'), const ToolTarget(DeepLinkTool.prayerTimes));
    });

    test('other hosts are ignored', () {
      for (final link in [
        'https://evil.com/f/K7Q2MX',
        'https://nour-community.com.evil.com/f/K7Q2MX',
        'https://evilnour-community.com/premium',
        'https://app.nour-community.com/premium',
        'https://user@nour-community.com/premium',
        'https://nour-community.co/premium',
      ]) {
        expect(p(link), isNull, reason: link);
      }
    });

    test('other schemes are ignored', () {
      for (final link in [
        'ftp://nour-community.com/premium',
        'javascript:alert(1)',
        'intent://nour-community.com/premium',
        'file:///premium',
        'mailto:hello@nour-community.com',
        'com.googleusercontent.apps.123:/oauth',
        '/premium',
        'premium',
        '',
        '   ',
      ]) {
        expect(p(link), isNull, reason: link);
      }
    });

    test('nour:// only for legacy mosque payloads, never the Stripe redirect', () {
      expect(p('nour://stripe-redirect'), isNull);
      expect(p('nour://stripe-redirect?payment_intent=pi_1'), isNull);
      expect(p('nour://premium'), isNull);
      expect(p('nour://f/K7Q2MX'), isNull);
      expect(p('nour://mosque/12'), const MosqueProfileTarget(mosqueId: 12));
      expect(p('nour://mosque-admin'), const MosqueAdminTarget());
      expect(p('nour://mosque-admin/stripe/return'), const MosqueAdminTarget());
    });

    test('root is Home, unknown paths keep the path only', () {
      expect(p(web), const HomeTarget());
      expect(p('$web/'), const HomeTarget());
      expect(p('$web/terms-of-use?x=secret'), const UnknownTarget('/terms-of-use'));
      expect(p('$web/privacy-policy'), const UnknownTarget('/privacy-policy'));
    });

    test('trailing slashes are tolerated', () {
      expect(p('$web/family/'), const FamilyHubTarget());
      expect(p('$web/dua/45/'), const DuaTarget(45));
    });
  });

  group('family', () {
    test('/f/{code} validates and normalizes the code', () {
      expect(p('$web/f/K7Q2MX'), const FamilyJoinTarget('K7Q2MX'));
      expect(p('$web/f/k7q-2mx'), const FamilyJoinTarget('K7Q2MX'));
      expect(p('$web/F/K7Q2MX'), const FamilyJoinTarget('K7Q2MX'));
      expect(p('$web/f/K7Q2MX')!.isFamilyInvite, isTrue);
    });

    test('invalid codes give the invalid-invite target', () {
      for (final code in ['K7Q2M', 'K7Q2MXX', 'O0I1L2', 'K7Q2M0', '%00%00', 'ABC']) {
        expect(p('$web/f/$code'), const InvalidFamilyInviteTarget(), reason: code);
      }
    });

    test('/f without a code or with extra segments is unknown', () {
      expect(p('$web/f'), isA<UnknownTarget>());
      expect(p('$web/f/K7Q2MX/extra'), isA<UnknownTarget>());
    });

    test('/family and /family/join?code=', () {
      expect(p('$web/family'), const FamilyHubTarget());
      expect(p('$web/family/join?code=K7Q2MX'), const FamilyJoinTarget('K7Q2MX'));
      expect(p('$web/family/join?code=k7q-2mx'), const FamilyJoinTarget('K7Q2MX'));
      expect(p('$web/family/join'), const InvalidFamilyInviteTarget());
      expect(p('$web/family/join?code=000000'), const InvalidFamilyInviteTarget());
      expect(p('$web/family/scan'), isA<UnknownTarget>());
    });

    test('FamilyCode.link round-trips', () {
      expect(DeepLinkTarget.parse(FamilyCode.link('K7Q2MX')), const FamilyJoinTarget('K7Q2MX'));
    });
  });

  group('premium', () {
    test('/premium?ctx=', () {
      expect(p('$web/premium'), const PaywallTarget(PaywallContext.deepLink));
      expect(p('$web/premium?ctx=home_banner'), const PaywallTarget(PaywallContext.homeBanner));
      expect(p('$web/premium?ctx=family'), const PaywallTarget(PaywallContext.family));
      expect(p('$web/premium?ctx=<script>'), const PaywallTarget(PaywallContext.deepLink));
      expect(p('$web/premium/x'), isA<UnknownTarget>());
    });
  });

  group('mosques (existing behaviour)', () {
    test('profile, tab, post, campaign', () {
      expect(p('$web/mosque/12'), const MosqueProfileTarget(mosqueId: 12));
      expect(p('$web/mosque/12?tab=news'), const MosqueProfileTarget(mosqueId: 12, tab: 'news'));
      expect(p('$web/mosque/12/prayers'), const MosqueProfileTarget(mosqueId: 12, tab: 'prayers'));
      expect(p('$web/mosque/12/post/7'), const MosqueProfileTarget(mosqueId: 12, tab: 'news', postId: 7));
      expect(p('$web/mosque/12/campaign/3'), const MosqueCampaignTarget(mosqueId: 12, campaignId: 3));
      expect(p('nour://mosque/12/campaign/3'), const MosqueCampaignTarget(mosqueId: 12, campaignId: 3));
      expect(p('nour://mosque/12?tab=donations'), const MosqueProfileTarget(mosqueId: 12, tab: 'donations'));
    });

    test('mosque admin', () {
      expect(p('$web/mosque-admin'), const MosqueAdminTarget());
      expect(p('$web/mosque-admin/stripe/return'), const MosqueAdminTarget());
    });

    test('invalid ids', () {
      expect(p('$web/mosque'), isA<UnknownTarget>());
      expect(p('$web/mosque/abc'), isA<UnknownTarget>());
      expect(p('$web/mosque/0'), isA<UnknownTarget>());
      expect(p('$web/mosque/-1'), isA<UnknownTarget>());
      expect(p('$web/mosque/12?tab=<x>'), const MosqueProfileTarget(mosqueId: 12));
    });
  });

  group('ShareServices links', () {
    test('ayah', () {
      expect(
        p(ShareServices.ayahLink(surahNumber: 2, ayahNumber: 255)),
        const AyahTarget(surah: 2, ayah: 255),
      );
    });

    test('hadith', () {
      expect(
        p(ShareServices.hadithLink(collectionId: 3, hadithId: 123)),
        const HadithTarget(collectionId: 3, hadithId: 123),
      );
    });

    test('dua', () {
      expect(p(ShareServices.duaLink(duaId: 45)), const DuaTarget(45));
    });

    test('adhkar with and without adhkarId', () {
      expect(
        p(ShareServices.adhkarLink(subcategoryId: 87)),
        const AdhkarTarget(subcategoryId: 87),
      );
      expect(
        p(ShareServices.adhkarLink(subcategoryId: 87, adhkarId: 4)),
        const AdhkarTarget(subcategoryId: 87, adhkarId: 4),
      );
      expect(p('$web/adhkar/87?adhkarId=abc'), const AdhkarTarget(subcategoryId: 87));
    });

    test('project', () {
      expect(p(ShareServices.projectLink(projectId: 12)), const ProjectTarget(12));
    });
  });

  group('content routes', () {
    test('surah / ayah bounds', () {
      expect(p('$web/${RoutePaths.surahDetail(surahId: 1)}'), const SurahTarget(1));
      expect(p('$web/surah/114'), const SurahTarget(114));
      expect(p('$web/surah/115'), isA<UnknownTarget>());
      expect(p('$web/surah/0'), isA<UnknownTarget>());
      expect(p('$web/surah/2/ayah/0'), isA<UnknownTarget>());
      expect(p('$web/surah/2/ayah/287'), isA<UnknownTarget>());
      expect(p('$web/surah/2/verse/3'), isA<UnknownTarget>());
      expect(p('$web/surah/99999999999999999999'), isA<UnknownTarget>());
    });

    test('hadith collection', () {
      expect(p('$web/${RoutePaths.hadithCollectionDetail(id: 3)}'), const HadithCollectionTarget(3));
      expect(p('$web/hadith/3'), isA<UnknownTarget>());
    });

    test('dhikr', () {
      expect(p('$web/dhikr/5'), const DhikrTarget(5));
      expect(p('$web/dhikr'), const ToolTarget(DeepLinkTool.dhikrsList));
    });
  });

  group('tool pages (RoutePaths)', () {
    final cases = <String, DeepLinkTool>{
      RoutePaths.prayerTimes: DeepLinkTool.prayerTimes,
      RoutePaths.qiblaFinder: DeepLinkTool.qiblaFinder,
      'qibla': DeepLinkTool.qiblaFinder,
      RoutePaths.hijriCalendar: DeepLinkTool.hijriCalendar,
      RoutePaths.zakatCalculator: DeepLinkTool.zakatCalculator,
      RoutePaths.dhikrsList: DeepLinkTool.dhikrsList,
      RoutePaths.adhkarsList: DeepLinkTool.adhkarsList,
      RoutePaths.quiz: DeepLinkTool.quiz,
      RoutePaths.dailyAyah: DeepLinkTool.dailyAyah,
      RoutePaths.dailyDua: DeepLinkTool.dailyDua,
      RoutePaths.duaLibrary: DeepLinkTool.duaLibrary,
    };
    cases.forEach((path, tool) {
      test('/$path', () {
        expect(p('$web/$path'), ToolTarget(tool));
        expect(p('$web/$path/extra'), isA<UnknownTarget>());
      });
    });
  });

  group('dua wall', () {
    test('/dua-wall opens the wall', () {
      expect(p('$web/${RoutePaths.duaWall}'), const DuaWallTarget());
    });
    test('/dua-wall/mine opens My duas (Ameen push)', () {
      expect(p('$web/${RoutePaths.duaWallMine}'), const DuaWallTarget(mine: true));
      expect(p('$web/dua-wall/MINE'), const DuaWallTarget(mine: true));
    });
    test('other sub-paths are unknown', () {
      expect(p('$web/dua-wall/create'), isA<UnknownTarget>());
      expect(p('$web/dua-wall/mine/1'), isA<UnknownTarget>());
    });
  });

  group('widgets', () {
    test('/widget/{kind}', () {
      expect(p('$web/widget/daily-ayah'), const WidgetTarget('daily-ayah'));
      expect(p('$web/widget/prayer'), const WidgetTarget('prayer'));
      expect(p('$web/widget'), isA<UnknownTarget>());
      expect(p('$web/widget/<x>'), isA<UnknownTarget>());
    });
  });

  test('analytics names never carry ids or codes', () {
    final targets = [
      p('$web/f/K7Q2MX'),
      p('$web/mosque/12/campaign/3'),
      p('$web/surah/2/ayah/255'),
      p('$web/hadith/3/123'),
      p('$web/adhkar/87?adhkarId=4'),
      p('$web/unknown/123'),
    ];
    for (final t in targets) {
      expect(t!.analyticsName, matches(RegExp(r'^[a-z_]+$')));
    }
  });
}

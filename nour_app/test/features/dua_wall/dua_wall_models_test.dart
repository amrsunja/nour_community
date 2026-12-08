import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/features/dua_wall/data/datasources/dua_wall_remote_datasource.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/features/dua_wall/data/models/dua_wall_my_dua_model.dart';
import 'package:nour/src/features/dua_wall/data/models/dua_wall_post_model.dart';
import 'package:nour/src/features/dua_wall/domain/dua_wall_report_reason.dart';

void main() {
  group('DuaWallRules (server: char_length(btrim(body)) between 3 and 280)', () {
    test('trims and counts code points', () {
      expect(DuaWallRules.isValid('  ab  '), isFalse);
      expect(DuaWallRules.isValid('abc'), isTrue);
      expect(DuaWallRules.isValid('a' * 280), isTrue);
      expect(DuaWallRules.isValid('a' * 281), isFalse);
      expect(DuaWallRules.lengthOf('🤲🤲🤲'), 3);
    });
  });

  group('DuaWallPostModel', () {
    test('anonymous rows carry no author', () {
      final d = DuaWallPostModel.fromJson({
        'id': 'a',
        'body': 'May Allah…',
        'language': 'fr',
        'is_anonymous': true,
        'author_name': null,
        'author_avatar_url': null,
        'ameen_count': 3,
        'has_ameened': false,
        'created_at': '2026-12-08T10:00:00Z',
        'seen': true,
      });
      expect(d.isAnonymous, isTrue);
      expect(d.authorName, isNull);
      expect(d.cursor, DuaWallFeedCursor(seen: true, createdAt: d.createdAt, id: 'a'));
      expect(d.copyWith(hasAmeened: true, ameenCount: 4).ameenCount, 4);
    });
  });

  group('DuaWallMyDuaModel', () {
    test('status mapping', () {
      expect(DuaWallStatus.fromString('under_review'), DuaWallStatus.underReview);
      expect(DuaWallStatus.fromString('published'), DuaWallStatus.published);
      expect(DuaWallStatus.fromString(null), DuaWallStatus.published);
    });
  });

  group('server error keys', () {
    test('known keys map to ApiErrorKey, unknown fall back', () {
      expect(DuaWallRemoteDatasource.keyFor('dua_daily_limit'), ApiErrorKey.duaDailyLimit);
      expect(DuaWallRemoteDatasource.keyFor('premium_required'), ApiErrorKey.premiumRequired);
      expect(DuaWallRemoteDatasource.keyFor('cannot_ameen_own_dua'), ApiErrorKey.cannotAmeenOwnDua);
      expect(DuaWallRemoteDatasource.keyFor('whatever'), ApiErrorKey.duaWallActionFailed);
    });
  });
}

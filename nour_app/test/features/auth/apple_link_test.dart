// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nour/src/features/auth/data/datasrouces/auth_remote_datasource.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _appleChannel = MethodChannel('com.aboutyou.dart_packages.sign_in_with_apple');

String _jwt(Map<String, dynamic> claims) {
  String part(Object o) => base64Url.encode(utf8.encode(json.encode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part(claims)}.c2ln';
}

Map<String, dynamic> _session(String id, {required bool anonymous}) {
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  return {
    'access_token': _jwt({'sub': id, 'exp': exp}),
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'r',
    'user': {
      'id': id,
      'aud': 'authenticated',
      'email': '',
      'is_anonymous': anonymous,
      'created_at': '2026-01-01T00:00:00Z',
      'app_metadata': {
        'providers': [if (!anonymous) 'apple'],
      },
      'user_metadata': <String, dynamic>{},
    },
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Bodies of the id-token calls, in order.
  final tokenCalls = <Map<String, dynamic>>[];
  var emailExistsCalls = 0;
  String? linkError;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost',
      anonKey: 'anon',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        http.Response reply(Object body, [int status = 200]) => http.Response(
              json.encode(body),
              status,
              headers: {'content-type': 'application/json'},
              request: request,
            );
        final path = request.url.path;
        if (path.endsWith('/signup')) return reply(_session('guest', anonymous: true));
        if (path.endsWith('/rpc/email_exists')) {
          emailExistsCalls++;
          return reply(false);
        }
        if (path.endsWith('/token')) {
          final body = json.decode(request.body) as Map<String, dynamic>;
          tokenCalls.add(body);
          if (body['link_identity'] == true) {
            if (linkError != null) return reply({'code': linkError, 'message': 'x'}, 422);
            return reply(_session('guest', anonymous: false));
          }
          return reply(_session('other', anonymous: false));
        }
        return reply({}, 404);
      }),
    );
  });

  void appleReturns({String? email}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _appleChannel,
      (call) async => {
        'type': 'appleid',
        'userIdentifier': 'apple-1',
        'authorizationCode': 'c',
        'identityToken': _jwt({'sub': 'apple-1', 'email': ?email}),
      },
    );
  }

  setUp(() async {
    tokenCalls.clear();
    emailExistsCalls = 0;
    linkError = null;
    await AuthRemoteDatasource().signInAnonymously();
  });

  Future<void> signInWithApple() async {
    final remote = AuthRemoteDatasource();
    await remote.connectApple(await remote.requestAppleCredential());
  }

  String? currentId() => Supabase.instance.client.auth.currentUser?.id;

  test('Apple shares no email: the guest account is kept', () async {
    appleReturns();
    await signInWithApple();
    expect(tokenCalls.single['link_identity'], isTrue);
    expect(emailExistsCalls, 0);
    expect(currentId(), 'guest');
    expect(AuthRemoteDatasource().isAnonymous(), isFalse);
  });

  test('no email, Apple account already used in Nour: signs into it', () async {
    linkError = 'identity_already_exists';
    appleReturns();
    await signInWithApple();
    expect(tokenCalls, hasLength(2));
    expect(currentId(), 'other');
  });

  test('no email, link refused for another reason: the login still works', () async {
    linkError = 'email_not_confirmed';
    appleReturns();
    await signInWithApple();
    expect(currentId(), 'other');
  });

  test('with an email: checked first, then linked', () async {
    appleReturns(email: 'a@example.com');
    await signInWithApple();
    expect(emailExistsCalls, 1);
    expect(currentId(), 'guest');
  });
}

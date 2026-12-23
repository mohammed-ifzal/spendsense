// Runs the real SupabaseService / AIService against an in-memory HTTP fake.
// No network: PostgREST and the claude-proxy are both MockClients.
import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const fakeUserId = 'user-1';

/// Every request the app sent to PostgREST since the last reset.
final List<http.Request> dbRequests = [];

/// Set per test; answers PostgREST requests.
http.Response Function(http.Request) dbHandler = (_) => jsonResponse([]);

http.Response jsonResponse(Object? body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

String _b64(Map<String, Object> m) =>
    base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');

/// Call from setUpAll. Signs in a fake user with a non-expiring session.
Future<void> initFakeBackend() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  dotenv.testLoad(fileInput: 'SUPABASE_URL=http://fake.test');
  await Supabase.initialize(
    url: 'http://fake.test',
    publishableKey: 'fake-key',
    debug: false,
    authOptions: const FlutterAuthClientOptions(
      autoRefreshToken: false,
      detectSessionInUri: false,
      localStorage: EmptyLocalStorage(),
    ),
    httpClient: MockClient((request) async {
      dbRequests.add(request);
      final res = dbHandler(request);
      return http.Response.bytes(res.bodyBytes, res.statusCode,
          headers: res.headers, request: request);
    }),
  );
  final token = '${_b64({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${_b64({'sub': fakeUserId, 'exp': 4102444800})}.sig';
  await Supabase.instance.client.auth.recoverSession(jsonEncode({
    'access_token': token,
    'refresh_token': 'r',
    'token_type': 'bearer',
    'expires_in': 3600,
    'user': {
      'id': fakeUserId,
      'aud': 'authenticated',
      'app_metadata': <String, Object>{},
      'user_metadata': <String, Object>{},
      'created_at': '2026-01-01T00:00:00Z',
    },
  }));
}

void resetFakeBackend() {
  dbRequests.clear();
  dbHandler = (_) => jsonResponse([]);
}

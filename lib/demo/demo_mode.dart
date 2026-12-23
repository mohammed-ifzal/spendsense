import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'demo_backend.dart';

/// The database client every screen uses: the real one, or the in-memory one
/// while the demo is open.
SupabaseClient get supabase => Demo._client ?? Supabase.instance.client;

/// "Try the demo" on the sign-in screen. Runs on made-up data held in memory:
/// no account, no network, and leaving it throws everything away. The real
/// client is never touched, so nothing about the demo is stored on the device.
class Demo {
  Demo._();

  static final active = ValueNotifier<bool>(false);
  static SupabaseClient? _client;

  static Future<void> start() async {
    if (active.value) return;
    seedDemo();
    final client = SupabaseClient(
      'https://demo.invalid',
      'demo',
      httpClient: demoClient,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    await client.auth.recoverSession(jsonEncode(demoSession()));
    _client = client;
    active.value = true;
  }

  static void stop() {
    final client = _client;
    if (client == null) return;
    _client = null;
    active.value = false;
    client.dispose();
  }
}

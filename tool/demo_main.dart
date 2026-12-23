// The app on made-up data with a pretend sign-in and pretend AI answers, for
// checking screens: no network, nothing saved. Never part of a build. The data
// and database are the ones behind "Try the demo" (lib/demo).
//   flutter run -d chrome --web-port=5051 -t tool/demo_main.dart
// Options: --dart-define=DEMO=empty | loading | error | signedout | setup
import 'dart:async';
import 'dart:convert';

import 'package:finance_tracker/core/app_events.dart';
import 'package:finance_tracker/core/format.dart';
import 'package:finance_tracker/core/spending.dart';
import 'package:finance_tracker/demo/demo_backend.dart';
import 'package:finance_tracker/main.dart';
import 'package:finance_tracker/models/recurring_payment.dart';
import 'package:finance_tracker/services/notification_service.dart';
import 'package:finance_tracker/services/quick_entry_service.dart';
import 'package:finance_tracker/services/widget_service.dart';
import 'package:flutter/material.dart' hide Row;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:home_widget/home_widget.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

export 'package:finance_tracker/demo/demo_backend.dart' hide demoClient;

/// full | empty | loading | error | signedout | setup
var mode = const String.fromEnvironment('DEMO', defaultValue: 'full');

void seed() => seedDemo(entries: mode == 'full', balances: mode != 'setup');

Future<http.Response> handle(http.Request req) async {
  await Future<void>.delayed(const Duration(milliseconds: 60));
  final path = req.url.path;
  if (path.contains('/rest/v1/')) {
    if (mode == 'loading') return Completer<http.Response>().future;
    if (mode == 'error') return json({'message': 'down', 'code': '500'}, 500);
    return answer(req);
  }
  if (path.endsWith('/delete-account')) return json({'deleted': true});
  if (!path.contains('/auth/')) return handleProxy(req);
  // On the phone: sign out, then sign in with this made-up pair to see the
  // first-run steps on an untouched ledger.
  if (path.endsWith('/logout')) return http.Response('', 204);
  if (path.endsWith('/token') && req.body.contains('demo@demo.test')) {
    mode = 'setup';
    demoUserId = 'demo-new-${DateTime.now().millisecondsSinceEpoch}';
    seed();
    return json(demoSession());
  }
  return json({'code': 'invalid_credentials', 'message': 'Invalid login credentials', 'error_code': 'invalid_credentials'}, 400);
}

http.Response handleProxy(http.Request req) {
  final body = jsonDecode(req.body) as Row;
  Row entry(num amount, String note, String category,
          {String direction = 'debit', String account = 'spending', num? own, int? count}) =>
      {
        'amount': amount, 'own_share': own, 'direction': direction, 'account': account,
        'category': category, 'note': note, 'is_split': own != null, 'split_count': count,
        'occurred_on': null, 'confidence': 'high',
      };
  final last = '${((body['messages'] as List).last as Map)['content']}'.toLowerCase();
  String text;
  if (body['output_config'] != null || body['output_format'] != null) {
    text = jsonEncode({
      'transactions': last.contains('moved')
          ? [
              entry(200, 'Metro card', 'transport'),
              entry(20, 'Chai', 'food'),
              entry(2000, 'Moved to Spending', 'transfer', account: 'savings'),
              entry(2000, 'Moved from Savings', 'transfer', direction: 'credit'),
            ]
          : last.contains('split')
              ? [entry(500, 'Team dinner', 'food', own: 100, count: 5)]
              : last.contains('hello')
                  ? <Row>[]
                  : [entry(20, 'Chai', 'food')],
    });
  } else {
    final now = DateTime.now();
    final safe = SafeToSpend.of(
      accountBalancePaise: ((db['accounts']!.first['starting_balance'] as num) * 100 + moved('spending') * 100).round(),
      accountId: 'spending',
      payments: db['recurring_payments']!.map(RecurringPayment.fromJson),
      now: now,
    );
    final after = (safe.leftPaise - 200000) ~/ safe.daysLeft;
    text = '**Yes, but it cuts into the rest of the month.**\n\nAfter this month’s bills, Spending has ${money(safe.leftPaise)} to last ${safe.daysLeft} days.\n\n'
        '| | |\n|---|---|\n| Safe to spend now | ${money(safe.perDayPaise)} a day |\n| After spending ₹2,000 | ${money(after)} a day |\n\nIt would come out of your shopping budget, which is ₹700.00 a month.';
  }
  return json({'stop_reason': 'end_turn', 'content': [{'type': 'text', 'text': text}]});
}

final demoClient = MockClient((r) async {
  final res = await handle(r);
  return http.Response.bytes(res.bodyBytes, res.statusCode,
      headers: res.headers, request: r);
});

/// Starts Supabase on the made-up data and signs in the demo user.
Future<void> initDemo() async {
  seed();
  dotenv.testLoad(
      fileInput: 'SUPABASE_URL=http://demo.test\nSUPABASE_ANON_KEY=demo');
  await Supabase.initialize(
    url: 'http://demo.test',
    publishableKey: 'demo',
    debug: false,
    httpClient: demoClient,
    authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage()),
  );
  if (mode != 'signedout') await signInDemo();
}

Future<void> signInDemo() =>
    Supabase.instance.client.auth.recoverSession(jsonEncode(demoSession()));

void main() {
  http.runWithClient(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await initDemo();
    // App lock is left off: it needs a finger, and the stored switch belongs
    // to the real app.
    await WidgetService.instance.init();
    await NotificationService.instance.init();
    QuickEntryService.init(appNavigatorKey);
    runApp(const FinanceTrackerApp());
    // --dart-define=PIN=true asks Android to place the home-screen widget.
    if (const bool.fromEnvironment('PIN')) {
      await Future<void>.delayed(const Duration(seconds: 3));
      await HomeWidget.requestPinWidget(androidName: 'SpendWidgetProvider');
    }
  }, () => demoClient);
}

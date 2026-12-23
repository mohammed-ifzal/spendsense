// Screens: setup, sign in, new password, lock and Ask.
import 'dart:async';
import 'dart:convert';

import 'package:finance_tracker/core/app_events.dart';
import 'package:finance_tracker/screens/advisor/advisor_screen.dart';
import 'package:finance_tracker/screens/auth/auth_screen.dart';
import 'package:finance_tracker/screens/auth/set_password_screen.dart';
import 'package:finance_tracker/screens/onboarding/setup_screen.dart';
import 'package:finance_tracker/services/app_lock_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'demo_main.dart' as demo;
import 'shots.dart';

Future<void> push(WidgetTester t, Widget screen) async {
  unawaited(appNavigatorKey.currentState!
      .push(MaterialPageRoute<void>(builder: (_) => screen)));
  await settle(t);
}

Future<void> setup(WidgetTester t,
    {int step = 1, double scale = 1, double width = 390}) async {
  await open(t, textScale: scale);
  t.view.physicalSize = Size(width, 844);
  for (final a in demo.db['accounts']!) {
    a['starting_balance'] = switch (a['id']) {
      'spending' => 18452.50,
      'savings' => 42310.0,
      _ => 0,
    };
    a['monthly_limit'] = a['id'] == 'spending' ? 20000 : null;
  }
  await push(t, SetupScreen(onDone: () {}));
  for (var i = 1; i < step; i++) {
    await tap(t, find.text('Next'));
  }
}

Future<void> signIn(WidgetTester t, {double scale = 1}) async {
  await open(t, textScale: scale);
  await push(t, const AuthScreen());
  await t.enterText(find.byType(TextField).at(0), 'you@example.com');
  await t.enterText(find.byType(TextField).at(1), 'wrongpass1');
  await tap(t, find.text('Sign in'));
}

Future<void> newPassword(WidgetTester t, {double scale = 1}) async {
  await open(t, textScale: scale);
  await push(t, SetPasswordScreen(onDone: () {}));
  await t.enterText(find.byType(TextField).at(0), 'longenough');
  await t.enterText(find.byType(TextField).at(1), 'longenough');
  await t.tap(find.byType(TextField).at(1));
  await settle(t);
}

Future<void> lock(WidgetTester t, {double scale = 1}) async {
  AppLockService.instance.enabled.value = true;
  addTearDown(() => AppLockService.instance.enabled.value = false);
  await open(t, textScale: scale);
}

/// The demo answer, after one round of tool calls as the real model makes.
final _withTools = MockClient((request) async {
  if (request.url.path.endsWith('claude-proxy')) {
    final messages = (jsonDecode(request.body) as Map)['messages'] as List;
    if ((messages.last as Map)['content'] is String) {
      return demo.json({
        'stop_reason': 'tool_use',
        'content': [
          for (final name in ['get_balances', 'get_recurring', 'get_budgets'])
            {'type': 'tool_use', 'id': name, 'name': name, 'input': {}},
        ],
      });
    }
  }
  final response = await demo.handle(request);
  return http.Response.bytes(response.bodyBytes, response.statusCode,
      headers: response.headers, request: request);
});

Future<void> ask(WidgetTester t, {double scale = 1, double width = 390}) async {
  await open(t, textScale: scale);
  t.view.physicalSize = Size(width, 844);
  await http.runWithClient(() async {
    await push(t, const AdvisorScreen());
    await t.enterText(find.byType(TextField),
        'Can I afford a ₹2,000 splurge right now?');
    await tap(t, find.byIcon(Icons.arrow_upward_rounded));
    await settle(t, 1200);
  }, () => _withTools);
}

void main() {
  initShots();
  for (var i = 1; i <= 4; i++) {
    shot('setup-$i', (t) async {
      await setup(t, step: i);
      if (i == 2) {
        await t.tap(find.byType(TextField).first);
        await settle(t);
      }
    });
    shot('setup-$i-big', (t) => setup(t, step: i, scale: 1.3, width: 340));
  }
  shot('setup-3-added', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('finance_tracker/quick_entry'),
        (call) async => call.method == 'addTile' ? 'added' : null);
    await setup(t, step: 3);
    await tap(t, find.text('Add the tile'));
  });
  shot('setup-3-manual', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('finance_tracker/quick_entry'),
        (call) async => call.method == 'addTile' ? 'manual' : null);
    await setup(t, step: 3);
    await tap(t, find.text('Add the tile'));
  });
  shot('setup-icons', (t) async {
    await setup(t);
    await tap(t, find.byIcon(Icons.work_outline_rounded).last);
  });
  shot('sign-in', signIn);
  shot('sign-in-big', (t) => signIn(t, scale: 1.3));
  // Only reachable with AuthScreen.signUpsOpen switched on.
  shot('sign-up', (t) async {
    await open(t);
    await push(t, const AuthScreen());
    if (!AuthScreen.signUpsOpen) return;
    await tap(t, find.text('Sign up'));
    await t.enterText(find.byType(TextField).at(0), 'you@example.com');
    await t.enterText(find.byType(TextField).at(1), 'longenough');
    await settle(t);
  });
  shot('new-password', newPassword);
  shot('new-password-big', (t) => newPassword(t, scale: 1.3));
  shot('lock', lock);
  shot('lock-big', (t) => lock(t, scale: 1.3));
  shot('advisor', ask);
  shot('advisor-big', (t) => ask(t, scale: 1.3, width: 340));
  shot('advisor-empty', (t) async {
    await open(t);
    await push(t, const AdvisorScreen());
  });
}

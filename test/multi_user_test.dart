import 'dart:convert';

import 'package:finance_tracker/core/constants.dart';
import 'package:finance_tracker/demo/demo_backend.dart' as demo;
import 'package:finance_tracker/demo/demo_mode.dart';
import 'package:finance_tracker/models/transaction.dart';
import 'package:finance_tracker/screens/activity/day_list.dart';
import 'package:finance_tracker/services/ai_service.dart';
import 'package:finance_tracker/services/supabase_service.dart';
import 'package:finance_tracker/theme/categories.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_backend.dart';

Transaction move(String id, String account, TxDirection direction,
        {double amount = 2000, DateTime? at, String? raw = 'moved 2000'}) =>
    Transaction(
      id: id,
      userId: 'u',
      accountId: account,
      amount: amount,
      direction: direction,
      category: 'transfer',
      merchantRaw: raw,
      occurredAt: at ?? DateTime(2026, 12, 1, 9),
    );

void main() {
  setUpAll(initFakeBackend);
  setUp(resetFakeBackend);
  final service = SupabaseService.instance;

  group('first accounts', () {
    test('a new user gets the neutral ones', () async {
      await service.ensureDefaultAccounts();
      final post = dbRequests.singleWhere((r) => r.method == 'POST');
      final names = [
        for (final a in jsonDecode(post.body) as List) (a as Map)['display_name']
      ];
      expect(names, ['Spending', 'Savings', 'Other']);
    });
    test('someone who already has accounts gets nothing new', () async {
      dbHandler = (_) => jsonResponse([
            {'id': 'a'}
          ]);
      await service.ensureDefaultAccounts();
      expect(dbRequests.where((r) => r.method != 'GET'), isEmpty);
    });
    test('the older key still means the spending account, first in line', () {
      expect(accountSortIndex('daily'), lessThan(accountSortIndex('business')));
      expect(accountSortIndex('business'), lessThan(accountSortIndex('older')));
    });
    test('typed categories get a fitting picture, unknown ones the plain one', () {
      expect(categoryStyle('Editing').icon, Icons.movie_outlined);
      expect(categoryStyle('Editing').label, 'Editing');
      expect(categoryStyle('subscription').icon, Icons.subscriptions_outlined);
      expect(categoryStyle('credit').icon, Icons.category_outlined);
      expect(categoryStyle('pottery').color, isNull);
    });
    test('longer income names still look like income', () {
      expect(categoryStyle('rental income').label, 'Income');
      expect(isIncomeCategory('food'), isFalse);
    });
  });

  group('AI limits', () {
    Future<Object?> parse(http.Response answer) => http.runWithClient(
        () async {
          try {
            return await AIService.instance.parseTransactions('chai 20');
          } on AiUnavailable catch (e) {
            return e;
          }
        },
        () => MockClient((_) async => answer));

    test('the daily limit is a calm message, not a failure', () async {
      final r = await parse(
          http.Response('{"error":"daily_limit","kind":"parse"}', 429));
      expect(r, isA<AiUnavailable>());
      expect('$r', contains('form still works'));
    });
    test('a login without AI gets a calm message too', () async {
      final r = await parse(http.Response('{"error":"ai_off"}', 403));
      expect('$r', contains('off for this account'));
      expect('$r', contains('form'));
    });
    test('a busy upstream is an ordinary failure', () async {
      expect(await parse(http.Response('{"error":"rate_limit"}', 429)), isNull);
    });
    test('the parser is told this user’s own accounts', () async {
      service.lastAccounts = const [];
      dbHandler = (r) => r.url.path.endsWith('/accounts')
          ? jsonResponse([
              {'id': '1', 'user_id': 'u', 'name': 'spending', 'display_name': 'Wallet'},
              {'id': '2', 'user_id': 'u', 'name': 'savings', 'display_name': 'Stash'},
            ])
          : jsonResponse([
              {'category': 'Pottery'}
            ]);
      late Map<String, dynamic> body;
      await http.runWithClient(
          () => AIService.instance.parseTransactions('chai 20'),
          () => MockClient((r) async {
                body = jsonDecode(r.body) as Map<String, dynamic>;
                return http.Response('{}', 500);
              }));
      expect(body['system'], contains('spending: "Wallet" (everyday spending)'));
      expect(body['system'], contains('pottery'));
      expect(jsonEncode(body['output_config']),
          contains('"enum":["spending","savings"]'));
      service.lastAccounts = const [];
    });
  });

  group('transfers', () {
    final out = move('1', 'a', TxDirection.debit);
    final into = move('2', 'b', TxDirection.credit);
    test('two entries saved together become one row', () {
      final rows = pairTransfers([into, out]);
      expect(rows.single, isA<Transfer>());
      expect((rows.single as Transfer).out.id, '1');
    });
    test('anything less certain stays as two', () {
      for (final other in [
        move('2', 'b', TxDirection.credit, amount: 1999),
        move('2', 'b', TxDirection.credit, at: DateTime(2026, 12, 1, 9, 1)),
        move('2', 'b', TxDirection.credit, raw: 'other'),
        move('2', 'a', TxDirection.credit),
        move('2', 'b', TxDirection.debit),
      ]) {
        expect(pairTransfers([out, other]).length, 2);
      }
    });
  });

  group('the demo', () {
    tearDown(Demo.stop);

    test('runs in memory and never reaches the real backend or Claude', () async {
      await Demo.start();
      await http.runWithClient(() async {
        expect((await service.getAccounts()).map((a) => a.displayName),
            ['Spending', 'Savings', 'Other']);
        await service.createTransaction(
            accountId: 'spending', amount: 20, direction: TxDirection.debit);
        expect((await service.getAccountBalances())['spending'], 8432.5);
        await expectLater(AIService.instance.parseTransactions('chai 20'),
            throwsA(isA<AiUnavailable>()));
        await expectLater(
            AIService.instance.chat(systemPrompt: '', messages: const []),
            throwsA(isA<AiUnavailable>()));
      }, () => MockClient((r) => fail('network call to ${r.url}')));
      expect(dbRequests, isEmpty);
    });

    test('leaving it goes back to the real client, with nothing kept', () async {
      await Demo.start();
      expect(service.currentUserId, demo.demoUserId);
      Demo.stop();
      expect(service.currentUserId, fakeUserId);
    });

    test('nothing in it is dated in the future', () {
      demo.seedDemo();
      final now = DateTime.now();
      for (final t in demo.db['transactions']!) {
        expect(DateTime.parse(t['occurred_at'] as String).isAfter(now), isFalse);
      }
    });
  });
}

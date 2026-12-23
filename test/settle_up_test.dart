import 'dart:convert';

import 'package:finance_tracker/models/person.dart';
import 'package:finance_tracker/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/fake_backend.dart';

Map<String, dynamic> row(String person, num amount, String direction,
        [String kind = 'share']) =>
    {
      'person_id': person,
      'amount': amount,
      'direction': direction,
      'kind': kind,
      'people': {'name': 'name-$person'},
    };

Future<Map<String, PersonSettlement>> settle(
    List<Map<String, dynamic>> rows) async {
  dbHandler = (_) => jsonResponse(rows);
  final list = await SupabaseService.instance.getSettlements();
  return {for (final s in list) s.personId: s};
}

void main() {
  setUpAll(initFakeBackend);
  setUp(resetFakeBackend);

  group('net per person (SupabaseService.getSettlements)', () {
    test('asks only for this user\'s unsettled rows', () async {
      await settle([]);
      final q = dbRequests.single.url.queryParameters;
      expect(q['user_id'], 'eq.$fakeUserId');
      expect(q['settled'], 'eq.false');
    });

    test('nets both directions per person and keeps people apart', () async {
      final s = await settle([
        row('a', 100.10, 'owes_me'),
        row('a', 0.20, 'owes_me'),
        row('a', 40, 'i_owe'),
        row('b', 75, 'i_owe'),
      ]);
      expect(s['a']!.owesMePaise, 10030);
      expect(s['a']!.iOwePaise, 4000);
      expect(s['a']!.netPaise, 6030);
      expect(s['b']!.netPaise, -7500);
      expect(s['b']!.name, 'name-b');
    });

    test('partial repayments reduce each side', () async {
      final s = await settle([
        row('a', 100, 'owes_me'),
        row('a', 30.50, 'owes_me', 'repayment'),
        row('b', 200, 'i_owe'),
        row('b', 50, 'i_owe', 'repayment'),
      ]);
      expect(s['a']!.netPaise, 6950);
      expect(s['b']!.netPaise, -15000);
    });

    test('full repayment nets to zero', () async {
      final s = await settle([
        row('a', 33.33, 'owes_me'),
        row('a', 33.33, 'owes_me', 'repayment'),
      ]);
      expect(s['a']!.netPaise, 0);
    });

    test('largest absolute position comes first', () async {
      dbHandler = (_) => jsonResponse(
          [row('small', 10, 'owes_me'), row('big', 500, 'i_owe')]);
      final list = await SupabaseService.instance.getSettlements();
      expect(list.map((s) => s.personId), ['big', 'small']);
    });
  });

  group('repayment and payable writes', () {
    const settlement = PersonSettlement(
        personId: 'p1', name: 'A', owesMePaise: 10000, iOwePaise: 0);

    test('recordRepayment sends rupees to record_repayment', () async {
      dbHandler = (_) => jsonResponse(null);
      await SupabaseService.instance.recordRepayment(
          settlement: settlement, accountId: 'acc', amountPaise: 3050);
      final req = dbRequests.single;
      expect(req.url.path, endsWith('/rpc/record_repayment'));
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['p_person_id'], 'p1');
      expect(body['p_account_id'], 'acc');
      expect(body['p_amount'], 30.5);
    });

    // The over-repayment rule itself lives in SQL (migration 008) and in the
    // dashboard dialog; this only checks a server rejection is not swallowed.
    test('a server rejection of a repayment reaches the caller', () async {
      dbHandler = (_) => jsonResponse(
          {'message': 'Repayment must be between 0 and the 100 outstanding.'},
          400);
      await expectLater(
        SupabaseService.instance.recordRepayment(
            settlement: settlement, accountId: 'acc', amountPaise: 10001),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('a payable is one i_owe share and no transaction', () async {
      dbHandler = (r) => r.url.path.endsWith('/people')
          ? jsonResponse({'id': 'p1', 'user_id': fakeUserId, 'name': 'A'})
          : jsonResponse(null, 201);
      await SupabaseService.instance
          .createStandalonePayable(name: 'A', amountPaise: 12345);
      expect(dbRequests.map((r) => r.url.path.split('/').last),
          ['people', 'transaction_people']);
      final body = jsonDecode(dbRequests.last.body) as Map<String, dynamic>;
      expect(body['amount'], 123.45);
      expect(body['direction'], 'i_owe');
      expect(body['kind'], 'share');
      expect(body.containsKey('transaction_id'), isFalse);
    });
  });
}

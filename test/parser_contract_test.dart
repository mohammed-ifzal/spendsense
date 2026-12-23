import 'dart:convert';

import 'package:finance_tracker/models/parsed_transaction.dart';
import 'package:finance_tracker/models/transaction.dart';
import 'package:finance_tracker/services/ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_backend.dart';

Map<String, dynamic> entry([Map<String, dynamic> over = const {}]) => {
      'amount': 500,
      'direction': 'debit',
      'account': 'daily',
      'category': 'food',
      'note': 'dinner',
      'is_split': false,
      'own_share': null,
      'split_count': null,
      'occurred_on': null,
      'confidence': 'high',
      ...over,
    };

/// Runs the real parseTransactions with [proxy] standing in for claude-proxy.
Future<List<ParsedTransaction>?> parseWith(http.Response proxy) =>
    http.runWithClient(() => AIService.instance.parseTransactions('text'),
        () => MockClient((_) async => proxy));

http.Response reply(String modelText, {String stop = 'end_turn'}) =>
    jsonResponse({
      'stop_reason': stop,
      'content': [
        {'type': 'text', 'text': modelText}
      ],
    });

http.Response entries(List<Map<String, dynamic>> list) =>
    reply(jsonEncode({'transactions': list}));

void main() {
  setUpAll(initFakeBackend);

  group('ParsedTransaction.fromJson', () {
    test('maps a full split entry', () {
      final p = ParsedTransaction.fromJson(entry({
        'is_split': true,
        'own_share': 100,
        'split_count': 5,
        'occurred_on': '2026-07-03',
      }));
      expect(p.amount, 500.0);
      expect(p.ownShare, 100.0);
      expect(p.direction, TxDirection.debit);
      expect(p.accountName, 'daily');
      expect(p.category, 'food');
      expect(p.note, 'dinner');
      expect(p.isSplit, isTrue);
      expect(p.splitCount, 5);
      expect(p.occurredOn, DateTime(2026, 7, 3));
      expect(p.isLowConfidence, isFalse);
    });

    test('low confidence flag', () {
      bool low(Object? c) =>
          ParsedTransaction.fromJson(entry({'confidence': c})).isLowConfidence;
      expect(low('low'), isTrue);
      expect(low('medium'), isFalse);
      expect(low('high'), isFalse);
      expect(low(null), isTrue);
    });

    test('null or non-positive amount stays blank', () {
      for (final a in [null, 0, -5]) {
        expect(ParsedTransaction.fromJson(entry({'amount': a})).amount, isNull,
            reason: '$a');
      }
    });

    test('missing fields fall back to safe defaults', () {
      final p = ParsedTransaction.fromJson({});
      expect(p.amount, isNull);
      expect(p.ownShare, isNull);
      expect(p.direction, TxDirection.debit);
      expect(p.accountName, isNull);
      expect(p.isSplit, isFalse);
      expect(p.occurredOn, isNull);
      expect(p.isLowConfidence, isTrue);
    });

    test('odd values are ignored', () {
      final p = ParsedTransaction.fromJson(entry({
        'direction': 'sideways',
        'own_share': -1,
        'occurred_on': 'yesterday',
        'extra': true,
      }));
      expect(p.direction, TxDirection.debit);
      expect(p.ownShare, isNull);
      expect(p.occurredOn, isNull);
    });
  });

  group('AIService.parseTransactions', () {
    test('returns multiple entries in order', () async {
      final r = await parseWith(entries([
        entry(),
        entry({'amount': 300, 'category': 'travel'}),
      ]));
      expect(r!.map((p) => p.amount), [500.0, 300.0]);
      expect(r.map((p) => p.category), ['food', 'travel']);
    });

    test('transfer pair stays a debit and a credit', () async {
      final r = await parseWith(entries([
        entry({'amount': 2000, 'category': 'transfer'}),
        entry({
          'amount': 2000,
          'direction': 'credit',
          'account': 'business',
          'category': 'transfer',
        }),
      ]));
      expect(r!.map((p) => p.direction),
          [TxDirection.debit, TxDirection.credit]);
      expect(r.map((p) => p.accountName), ['daily', 'business']);
      expect(r.every((p) => p.category == 'transfer'), isTrue);
    });

    test('empty array is a valid result, not a failure', () async {
      expect(await parseWith(entries([])), isEmpty);
    });

    test('failures return null', () async {
      final failures = {
        'proxy error': jsonResponse({'error': 'x'}, 500),
        'refusal': reply('{"transactions":[]}', stop: 'refusal'),
        'body not JSON': http.Response('<html>', 200),
        'model text not JSON': reply('sorry'),
        'no text block': jsonResponse({'content': <Object>[]}),
        'amount as string': entries([
          entry({'amount': '500'})
        ]),
      };
      for (final f in failures.entries) {
        expect(await parseWith(f.value), isNull, reason: f.key);
      }
    });
  });
}

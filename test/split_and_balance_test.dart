import 'dart:convert';

import 'package:finance_tracker/core/money.dart';
import 'package:finance_tracker/models/account.dart';
import 'package:finance_tracker/models/person.dart';
import 'package:finance_tracker/models/transaction.dart';
import 'package:finance_tracker/services/ai_service.dart';
import 'package:finance_tracker/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_backend.dart';

// MIRROR of the SQL view account_balances (migration 005), not app code:
// starting_balance + credits - debits, for one account, in paise.
int mirrorBalancePaise(Account account, List<Transaction> ledger) => ledger
    .where((t) => t.accountId == account.id)
    .fold(
        paiseFromDouble(account.startingBalance),
        (sum, t) =>
            sum + (t.isCredit ? 1 : -1) * paiseFromDouble(t.amount));

const account = Account(
    id: 'a',
    userId: fakeUserId,
    name: 'daily',
    displayName: 'Daily',
    startingBalance: 1000.10);

Transaction tx(
  double amount, {
  TxDirection direction = TxDirection.debit,
  String? category,
  TxSource source = TxSource.manual,
  double? ownShare,
}) =>
    Transaction(
      id: 't',
      userId: fakeUserId,
      accountId: 'a',
      amount: amount,
      direction: direction,
      category: category,
      source: source,
      isSplit: ownShare != null,
      ownShare: ownShare,
      splitTotal: ownShare == null ? null : amount,
      occurredAt: DateTime(2026, 7, 3, 12),
    );

void main() {
  setUpAll(initFakeBackend);
  setUp(resetFakeBackend);

  group('balance (mirror of the SQL view)', () {
    test('starting balance plus signed amounts, exact to the paisa', () {
      expect(
          mirrorBalancePaise(account, [
            tx(0.20, direction: TxDirection.credit),
            tx(0.30),
          ]),
          100000);
    });

    test('a split I paid counts the full amount', () {
      expect(mirrorBalancePaise(account, [tx(500, ownShare: 100)]), 50010);
    });

    test('a payable alone has no effect until repaid', () {
      // A payable is not a Transaction, so the ledger is empty.
      expect(mirrorBalancePaise(account, []), 100010);
      expect(mirrorBalancePaise(account, [tx(100, category: 'repayment')]),
          90010);
    });

    test('transfers and corrections move balances', () {
      expect(
          mirrorBalancePaise(account, [
            tx(200, category: 'transfer'),
            tx(50,
                direction: TxDirection.credit, source: TxSource.adjustment),
          ]),
          85010);
    });
  });

  test('transfers and corrections are not spending or income', () {
    expect(tx(1).isSpendOrIncome, isTrue);
    expect(tx(1, category: 'repayment').isSpendOrIncome, isTrue);
    expect(tx(1, category: 'transfer').isSpendOrIncome, isFalse);
    expect(tx(1, source: TxSource.adjustment).isSpendOrIncome, isFalse);
  });

  test('month summary: own_share for personal spend, amount for cash flow',
      () async {
    late String prompt;
    await http.runWithClient(
      () => AIService.instance.summarizeMonth(
        month: DateTime(2026, 7),
        accounts: const [account],
        transactions: [
          tx(500, category: 'food', ownShare: 100),
          tx(40, category: 'food'),
          tx(2000, category: 'transfer'),
          tx(9, source: TxSource.adjustment, category: 'adjustment'),
        ],
      ),
      () => MockClient((r) async {
        prompt = (jsonDecode(r.body) as Map)['messages'][0]['content']
            as String;
        return jsonResponse({'content': <Object>[]});
      }),
    );
    expect(prompt, contains('food: ₹140'));
    expect(prompt, contains('Total out: ₹540'));
    expect(prompt, contains('Daily: net ₹-2549'));
    expect(prompt, isNot(contains('transfer: ')));
    expect(prompt, isNot(contains('adjustment: ')));
  });

  group('service money writes and totals', () {
    test('balance adjustment is computed in paise', () async {
      dbHandler = (_) => jsonResponse(null);
      final t = await SupabaseService.instance.createBalanceAdjustment(
          accountId: 'a', currentBalance: 100.10, actualBalance: 100.30);
      expect(t!.amount, 0.20);
      expect(t.direction, TxDirection.credit);
      expect(t.source, TxSource.adjustment);
    });

    test('matching balances write nothing', () async {
      final t = await SupabaseService.instance.createBalanceAdjustment(
          accountId: 'a', currentBalance: 0.3, actualBalance: 0.1 + 0.2);
      expect(t, isNull);
      expect(dbRequests, isEmpty);
    });

    test('monthly debit totals use full amounts and exclude corrections',
        () async {
      dbHandler = (_) => jsonResponse([
            {'account_id': 'a', 'amount': 0.10},
            {'account_id': 'a', 'amount': 0.20},
          ]);
      final totals = await SupabaseService.instance.getMonthlyDebitTotals();
      expect(totals, {'a': 0.30});
      final q = dbRequests.single.url.queryParameters;
      expect(q['select'], 'account_id,amount');
      expect(q['direction'], 'eq.debit');
      expect(q['source'], 'neq.adjustment');
    });

    // Reconciliation is enforced in SQL and in private widget state; these
    // cover only what the client hands the database.
    test('split shares are sent to save_transaction to the paisa', () async {
      dbHandler = (_) => jsonResponse(null);
      final shares = evenSplitPaise(10000, 3, 0);
      await SupabaseService.instance.saveTransaction(
        tx(100, ownShare: rupeesFromPaise(shares[0])),
        people: [
          for (var i = 1; i < 3; i++)
            SplitPersonInput(
                name: 'p$i',
                amountPaise: shares[i],
                direction: SettleDirection.owesMe),
        ],
      );
      final body = jsonDecode(dbRequests.single.body) as Map<String, dynamic>;
      final links = body['p_links'] as List;
      final sent = [
        paiseFromDouble((body['p_tx']['own_share'] as num).toDouble()),
        for (final l in links)
          paiseFromDouble((l['amount'] as num).toDouble()),
      ];
      expect(sent, [3334, 3333, 3333]);
      expect(body['p_tx']['amount'], 100);
    });

    test('an edit that leaves people untouched sends p_links null', () async {
      dbHandler = (_) => jsonResponse(null);
      await SupabaseService.instance.saveTransaction(tx(100, ownShare: 40));
      final body = jsonDecode(dbRequests.single.body) as Map<String, dynamic>;
      expect(body.containsKey('p_links'), isTrue);
      expect(body['p_links'], isNull);
    });
  });
}

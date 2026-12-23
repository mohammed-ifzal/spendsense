import 'package:finance_tracker/models/account.dart';
import 'package:finance_tracker/models/parsed_transaction.dart';
import 'package:finance_tracker/models/transaction.dart';
import 'package:finance_tracker/screens/transactions/entry_draft.dart';
import 'package:flutter_test/flutter_test.dart';

const accounts = [
  Account(id: 'D', userId: 'u', name: 'daily', displayName: 'Daily'),
  Account(id: 'B', userId: 'u', name: 'business', displayName: 'Business'),
];

ParsedTransaction p(double? amount,
        {TxDirection direction = TxDirection.debit,
        String? account = 'daily',
        String category = 'food',
        double? own}) =>
    ParsedTransaction(
        amount: amount, direction: direction, accountName: account,
        category: category, note: 'n', isSplit: own != null, ownShare: own,
        splitCount: own == null ? null : 5, confidence: 'high');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final debit = p(2000, account: 'business', category: 'transfer');
  final credit =
      p(2000, direction: TxDirection.credit, category: 'transfer');

  test('a matching debit and credit become one transfer, saved as two', () {
    for (final order in [[debit, credit], [credit, debit]]) {
      final drafts = EntryDraft.fromParsed([p(20), ...order], accounts);
      expect(drafts.length, 2);
      final t = drafts[1];
      expect((t.accountId, t.toAccountId), ('B', 'D'));
      final rows = t.toTransactions(userId: 'u', rawText: 'raw');
      expect(rows.map((r) => (r.accountId, r.direction, r.amount)), [
        ('B', TxDirection.debit, 2000.0),
        ('D', TxDirection.credit, 2000.0),
      ]);
      expect(rows.every((r) => r.category == 'transfer' && r.merchantRaw == 'raw'),
          isTrue);
      expect(rows[0].id, isNot(rows[1].id));
      expect(t.toTransactions(userId: 'u', rawText: 'raw').map((r) => r.id),
          rows.map((r) => r.id), reason: 'a retry keeps the ids');
    }
  });

  test('editing the transfer changes both sides', () {
    final t = EntryDraft.fromParsed([debit, credit], accounts).single;
    t.amount.text = '1,500.50';
    expect(t.toTransactions(userId: 'u', rawText: '').map((r) => r.amount),
        [1500.5, 1500.5]);
    t.toAccountId = 'B';
    expect(t.problem, isNotNull);
  });

  test('unclear transfers stay separate', () {
    expect(EntryDraft.fromParsed([debit, p(1900, direction: TxDirection.credit, category: 'transfer')], accounts).length, 2);
    expect(EntryDraft.fromParsed([debit, p(2000, account: 'business', direction: TxDirection.credit, category: 'transfer')], accounts).length, 2);
    expect(EntryDraft.fromParsed([debit], accounts).single.isTransfer, isFalse);
  });

  test('a split keeps its own share; as money in it is no split', () {
    final d = EntryDraft.fromParsed([p(500, own: 100)], accounts).single;
    var row = d.toTransactions(userId: 'u', rawText: '').single;
    expect((row.isSplit, row.ownShare, row.splitTotal, row.splitCount),
        (true, 100.0, 500.0, 5));
    d.ownShare.text = '501';
    expect(d.problem, isNotNull);
    d.direction = TxDirection.credit;
    expect(d.problem, isNull);
    row = d.toTransactions(userId: 'u', rawText: '').single;
    expect((row.isSplit, row.ownShare), (false, null));
  });

  test('missing or zero amounts block saving', () {
    final d = EntryDraft.fromParsed([p(null)], accounts).single;
    expect(d.problem, isNotNull);
    d.amount.text = '0';
    expect(d.problem, isNotNull);
    d.amount.text = '10.005';
    expect(d.problem, isNotNull);
    d.amount.text = '10';
    expect(d.problem, isNull);
  });
}

import 'dart:convert';

import 'package:finance_tracker/models/transaction.dart';
import 'package:finance_tracker/services/export_service.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction tx({
  double amount = 500,
  TxDirection direction = TxDirection.debit,
  String? category = 'food',
  String? note,
  double? ownShare,
}) =>
    Transaction(
      id: 'id',
      userId: 'u',
      accountId: 'a',
      amount: amount,
      direction: direction,
      category: category,
      note: note,
      isSplit: ownShare != null,
      ownShare: ownShare,
      splitTotal: ownShare == null ? null : amount,
      occurredAt: DateTime(2026, 3, 5, 23, 59),
    );

/// The data rows, without the header or the last line break.
List<String> rows(List<Transaction> txs) =>
    (buildCsv(txs, {'a': 'Daily'}).split('\r\n')..removeLast())
        .skip(1)
        .toList();

void main() {
  test('starts with a UTF-8 byte order mark and the header, CRLF ends', () {
    final csv = buildCsv([], {});
    expect(utf8.encode(csv).take(3), [0xEF, 0xBB, 0xBF]);
    expect(
        csv,
        '\uFEFFdate,account,direction,amount,own_share,category,note,'
        'is_split,split_total\r\n');
  });

  test('plain numbers with two decimals, local date', () {
    expect(rows([tx(amount: 123456.5, ownShare: 0.05, note: 'Dinner')]), [
      '2026-03-05,Daily,debit,123456.50,0.05,food,Dinner,true,123456.50',
    ]);
    expect(rows([tx(amount: 20, direction: TxDirection.credit)]),
        ['2026-03-05,Daily,credit,20.00,,food,,false,']);
  });

  test('quotes commas, quotes and line breaks', () {
    expect(rows([tx(note: 'tea, "chai"\nand buns')]).single,
        contains(',"tea, ""chai""\nand buns",false,'));
  });

  test('text that looks like a formula is prefixed', () {
    for (final note in ['=1+1', '+91', '-5', '@sum']) {
      expect(rows([tx(note: note, category: note)]).single,
          contains(",'$note,'$note,false,"));
    }
    expect(rows([tx(note: '=HYPERLINK("x","y")')]).single,
        contains(''',"'=HYPERLINK(""x"",""y"")",'''));
  });
}

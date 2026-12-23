import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/account.dart';
import '../../models/transaction.dart';
import '../../widgets/widgets.dart';
import 'entry_detail_screen.dart';
import 'transfer_screen.dart';

/// One day's rows in order: a [Transaction], or a [Transfer] in place of its
/// two entries.
List<Object> pairTransfers(List<Transaction> txs) {
  final rest = [...txs];
  final out = <Object>[];
  while (rest.isNotEmpty) {
    final t = rest.removeAt(0);
    final i = rest.indexWhere((o) => Transfer.of(t, o) != null);
    out.add(i == -1 ? t : Transfer.of(t, rest.removeAt(i))!);
  }
  return out;
}

/// Entries (newest first) split into days.
List<List<Transaction>> groupByDay(List<Transaction> txs) {
  final days = <List<Transaction>>[];
  DateTime? day;
  for (final t in txs) {
    final d = dateOnly(t.occurredAt);
    if (d != day) {
      days.add([]);
      day = d;
    }
    days.last.add(t);
  }
  return days;
}

/// One day's heading and rows.
class DayGroup extends StatelessWidget {
  final List<Transaction> txs;
  final Map<String, String> accountNames;
  final int? spentPaise;
  final bool first;

  const DayGroup(this.txs,
      {super.key,
      required this.accountNames,
      this.spentPaise,
      this.first = false});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DayHeader(dayHeading(txs.first.occurredAt),
              spentPaise: spentPaise, first: first),
          for (final item in pairTransfers(txs))
            switch (item) {
              Transfer() => TransferRow(item,
                  accountNames: accountNames,
                  onTap: () => openPage(context,
                      TransferScreen(item, accountNames: accountNames))),
              _ => TransactionRow(item as Transaction,
                  accountName: accountNames[item.accountId],
                  onTap: () =>
                      openPage(context, EntryDetailScreen(tx: item))),
            },
        ],
      );
}

/// Day groups without totals, for Home.
class DayList extends StatelessWidget {
  final List<Transaction> txs;
  final List<Account> accounts;

  const DayList(this.txs, {super.key, required this.accounts});

  @override
  Widget build(BuildContext context) {
    final names = {for (final a in accounts) a.id: a.displayName};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, day) in groupByDay(txs).indexed)
          DayGroup(day, accountNames: names, first: i == 0),
      ],
    );
  }
}

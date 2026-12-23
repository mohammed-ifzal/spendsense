import 'dart:convert';

import 'package:share_plus/share_plus.dart';

import '../core/money.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import 'supabase_service.dart';

const _header = [
  'date',
  'account',
  'direction',
  'amount',
  'own_share',
  'category',
  'note',
  'is_split',
  'split_total',
];

/// Entries as CSV, in the order given. [accountNames] is id -> display name.
/// Starts with a byte order mark so Excel reads it as UTF-8.
String buildCsv(List<Transaction> txs, Map<String, String> accountNames) {
  final out = StringBuffer('\uFEFF')..write('${_header.join(',')}\r\n');
  for (final t in txs) {
    final day = t.occurredAt;
    out.write([
      '${day.year}-${_two(day.month)}-${_two(day.day)}',
      _text(accountNames[t.accountId] ?? ''),
      t.direction.name,
      _number(t.amount),
      _number(t.ownShare),
      _text(t.category ?? ''),
      _text(t.note ?? ''),
      '${t.isSplit}',
      _number(t.splitTotal),
    ].join(','));
    out.write('\r\n');
  }
  return out.toString();
}

String _two(int n) => n.toString().padLeft(2, '0');

/// "1234.50": two decimals, no symbol or grouping; empty for null.
String _number(double? value) {
  if (value == null) return '';
  final paise = paiseFromDouble(value);
  final abs = paise.abs();
  return '${paise < 0 ? '-' : ''}${abs ~/ 100}.${_two(abs % 100)}';
}

/// Typed text: kept from running as a spreadsheet formula, and quoted.
String _text(String value) {
  final safe = value.startsWith(RegExp(r'[=+\-@\t\r]')) ? "'$value" : value;
  return safe.contains(RegExp('[,"\r\n]'))
      ? '"${safe.replaceAll('"', '""')}"'
      : safe;
}

/// Shares the entries of [accounts] from [start] up to but not including
/// [end]. False, sharing nothing, when there are none.
Future<bool> exportEntries({
  required DateTime start,
  required DateTime end,
  required List<Account> accounts,
}) async {
  final names = {for (final a in accounts) a.id: a.displayName};
  final all = await SupabaseService.instance
      .getTransactionsBetween(start, end)
      .timeout(const Duration(seconds: 60));
  final txs = all.where((t) => names.containsKey(t.accountId)).toList();
  if (txs.isEmpty) return false;
  final last = DateTime(end.year, end.month, end.day - 1);
  String date(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
  final fileName = 'spendsense-${date(start)}-to-${date(last)}.csv';
  await SharePlus.instance.share(ShareParams(
    files: [
      XFile.fromData(utf8.encode(buildCsv(txs, names)), mimeType: 'text/csv'),
    ],
    fileNameOverrides: [fileName],
  ));
  return true;
}

import 'package:intl/intl.dart';

import '../models/transaction.dart';
import '../theme/categories.dart';
import 'constants.dart';
import 'money.dart';

/// Whole rupees with Indian grouping: 123456 -> "1,23,456".
String groupRupees(int rupees) {
  final digits = rupees.abs().toString();
  if (digits.length <= 3) return digits;
  final head = digits.substring(0, digits.length - 3);
  final buffer = StringBuffer();
  for (var i = 0; i < head.length; i++) {
    if (i > 0 && (head.length - i).isEven) buffer.write(',');
    buffer.write(head[i]);
  }
  return '$buffer,${digits.substring(digits.length - 3)}';
}

/// The two halves of a hero amount: ("1,122", "61"). Never signed.
(String, String) splitMoney(int paise) {
  final abs = paise.abs();
  return (groupRupees(abs ~/ 100), (abs % 100).toString().padLeft(2, '0'));
}

/// "₹1,23,456.00", with a minus only when negative.
String money(int paise) {
  final (whole, part) = splitMoney(paise);
  return '${paise < 0 ? '−' : ''}$kRupeeSymbol$whole.$part';
}

/// "−₹500.00" or "+₹25,000.00".
String signedMoney(int paise, {required bool credit}) =>
    '${credit ? '+' : '−'}${money(paise.abs())}';

/// Text for a money input: "18,452.50". [paiseFromText] reads it back.
String moneyInput(int paise) {
  final (whole, part) = splitMoney(paise);
  return '${paise < 0 ? '-' : ''}$whole.$part';
}

/// Chart labels drop paise: "₹1,180".
String chartMoney(int paise) =>
    '$kRupeeSymbol${groupRupees((paise / 100).round())}';

/// "₹24.9k", "₹1.2L".
String chartMoneyShort(int paise) {
  final r = paise / 100;
  if (r >= 100000) return '$kRupeeSymbol${(r / 100000).toStringAsFixed(1)}L';
  if (r >= 1000) return '$kRupeeSymbol${(r / 1000).toStringAsFixed(1)}k';
  return '$kRupeeSymbol${r.round()}';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole calendar days from [a] to [b] (unaffected by clock changes).
int daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

/// "27 December", with the year only when it isn't this year.
String dayMonth(DateTime d, {DateTime? now}) =>
    DateFormat(d.year == (now ?? DateTime.now()).year
            ? 'd MMMM'
            : 'd MMMM yyyy')
        .format(d);

/// Headings in a list: "Today", "Yesterday", "Monday 21 December".
String dayHeading(DateTime d, {DateTime? now}) {
  final today = now ?? DateTime.now();
  return switch (daysBetween(d, today)) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => '${DateFormat('EEEE').format(d)} ${dayMonth(d, now: today)}',
  };
}

/// Second lines and fields: "Today", "Yesterday", "12 December".
String dayShort(DateTime d, {DateTime? now}) {
  final today = now ?? DateTime.now();
  return switch (daysBetween(d, today)) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => dayMonth(d, now: today),
  };
}

/// "In 4 days, 27 December", "Due today", "2 days late, 21 December".
String dueText(DateTime due, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final days = daysBetween(today, due);
  final date = dayMonth(due, now: today);
  if (days == 0) return 'Due today';
  if (days == 1) return 'Tomorrow, $date';
  if (days == -1) return '1 day late, $date';
  return days < 0 ? '${-days} days late, $date' : 'In $days days, $date';
}

/// What an entry is called in lists: its note, else its category.
String entryTitle(Transaction tx) {
  final note = tx.note?.trim() ?? '';
  return note.isNotEmpty ? note : categoryStyle(tx.category).label;
}

int amountPaise(Transaction tx) => paiseFromDouble(tx.amount);

/// My own part of an entry: own_share for splits, else the full amount.
int ownPaise(Transaction tx) =>
    paiseFromDouble(tx.isSplit ? (tx.ownShare ?? tx.amount) : tx.amount);

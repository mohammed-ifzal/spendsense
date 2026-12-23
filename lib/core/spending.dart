import '../models/recurring_payment.dart';
import '../models/transaction.dart';
import 'format.dart';
import 'money.dart';

// The numbers behind Home, Insights and Plan. Pure functions, integer paise.


/// Personal spending in one entry: my own share, and nothing for income,
/// transfers and corrections.
int spentPaise(Transaction tx) =>
    tx.isCredit || !tx.isSpendOrIncome ? 0 : ownPaise(tx);

int totalSpent(Iterable<Transaction> txs) =>
    txs.fold(0, (sum, t) => sum + spentPaise(t));

/// category key ('' = none) -> spent. Categories with nothing are left out.
Map<String, int> spentByCategory(Iterable<Transaction> txs) {
  final out = <String, int>{};
  for (final t in txs) {
    final spent = spentPaise(t);
    if (spent == 0) continue;
    final key = t.category?.trim().toLowerCase() ?? '';
    out[key] = (out[key] ?? 0) + spent;
  }
  return out;
}

/// One bill inside "How it's worked out".
class DueBill {
  final RecurringPayment payment;
  final DateTime due;
  const DueBill(this.payment, this.due);

  int get paise => paiseFromDouble(payment.amount);
}

/// Bills still to pay by the end of [now]'s month, soonest first. An overdue
/// bill counts once; a weekly bill also counts once per due date left.
List<DueBill> billsLeftThisMonth(
    Iterable<RecurringPayment> payments, DateTime now) {
  final today = dateOnly(now);
  final monthEnd = DateTime(now.year, now.month + 1, 0);
  final out = <DueBill>[];
  for (final p in payments.where((p) => p.active)) {
    var due = dateOnly(p.nextDue);
    if (due.isBefore(today)) {
      out.add(DueBill(p, due));
      while (due.isBefore(today)) {
        due = _next(p, due);
      }
    }
    while (!due.isAfter(monthEnd)) {
      out.add(DueBill(p, due));
      due = _next(p, due);
    }
  }
  return out..sort((a, b) => a.due.compareTo(b.due));
}

DateTime _next(RecurringPayment p, DateTime from) =>
    dateOnly(p.cadence == RecurringCadence.weekly
        // Not Duration(days: 7): that drifts across a clock change.
        ? DateTime(from.year, from.month, from.day + 7)
        : RecurringPayment.advance(from, p.cadence,
            anchorDay: p.anchorDay ?? p.nextDue.day));

/// Safe to spend today = (spending account − its bills left this month)
/// ÷ days left including today.
class SafeToSpend {
  /// What the user calls the spending account.
  final String accountName;
  final int balancePaise;
  final List<DueBill> bills;
  final int daysLeft;

  const SafeToSpend({
    this.accountName = 'Spending',
    required this.balancePaise,
    required this.bills,
    required this.daysLeft,
  });

  factory SafeToSpend.of({
    required int accountBalancePaise,
    required String accountId,
    String accountName = 'Spending',
    required Iterable<RecurringPayment> payments,
    required DateTime now,
  }) =>
      SafeToSpend(
        accountName: accountName,
        balancePaise: accountBalancePaise,
        bills: billsLeftThisMonth(
            payments.where((p) => p.accountId == accountId), now),
        daysLeft: DateTime(now.year, now.month + 1, 0).day - now.day + 1,
      );

  int get billsPaise => bills.fold(0, (sum, b) => sum + b.paise);
  int get leftPaise => balancePaise - billsPaise;

  /// Bills are more than the account has.
  bool get isShort => leftPaise < 0;

  /// Rounded down, so spending it every day never overshoots.
  int get perDayPaise => isShort ? 0 : leftPaise ~/ daysLeft;
}

/// Spent on each of the seven days ending today, oldest first.
List<(DateTime, int)> lastSevenDays(Iterable<Transaction> txs, DateTime now) {
  final days = [
    for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i),
  ];
  final spent = <DateTime, int>{for (final d in days) d: 0};
  for (final t in txs) {
    final day = dateOnly(t.occurredAt);
    if (spent.containsKey(day)) spent[day] = spent[day]! + spentPaise(t);
  }
  return [for (final d in days) (d, spent[d]!)];
}

/// Days of [month] (1-based) without own-share spending from the account. Only days
/// that are over count, so today is never in here.
Set<int> noSpendDays(
  Iterable<Transaction> txs, {
  required String accountId,
  required DateTime month,
  required DateTime now,
}) {
  final today = dateOnly(now);
  final length = DateTime(month.year, month.month + 1, 0).day;
  final days = {
    for (var d = 1; d <= length; d++)
      if (DateTime(month.year, month.month, d).isBefore(today)) d,
  };
  for (final t in txs) {
    if (t.accountId == accountId &&
        t.occurredAt.year == month.year &&
        t.occurredAt.month == month.month &&
        spentPaise(t) > 0) {
      days.remove(t.occurredAt.day);
    }
  }
  return days;
}

enum InsightPeriod { week, month, quarter, year, custom }

/// A period up to today, and the same number of days one period earlier.
class PeriodRange {
  final InsightPeriod period;
  final DateTime start;

  /// Exclusive.
  final DateTime end;
  final DateTime previousStart;
  final DateTime previousEnd;

  const PeriodRange({
    required this.period,
    required this.start,
    required this.end,
    required this.previousStart,
    required this.previousEnd,
  });

  /// [from] and [to] (both inclusive) are only used by
  /// [InsightPeriod.custom].
  factory PeriodRange.of(InsightPeriod period, DateTime now,
      {DateTime? from, DateTime? to}) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    late DateTime start, previousStart;
    var end = tomorrow;
    switch (period) {
      case InsightPeriod.week:
        start = DateTime(now.year, now.month, now.day - (now.weekday - 1));
        previousStart = DateTime(start.year, start.month, start.day - 7);
      case InsightPeriod.month:
        start = DateTime(now.year, now.month);
        previousStart = DateTime(now.year, now.month - 1);
      case InsightPeriod.quarter:
        start = DateTime(now.year, now.month - (now.month - 1) % 3);
        previousStart = DateTime(start.year, start.month - 3);
      case InsightPeriod.year:
        start = DateTime(now.year);
        previousStart = DateTime(now.year - 1);
      case InsightPeriod.custom:
        start = dateOnly(from ?? now);
        final last = to ?? now;
        end = DateTime(last.year, last.month, last.day + 1);
        final days = daysBetween(start, end);
        previousStart = DateTime(start.year, start.month, start.day - days);
    }
    final days = daysBetween(start, end);
    var previousEnd = DateTime(
        previousStart.year, previousStart.month, previousStart.day + days);
    // 31 March against February: stop where this period starts.
    if (previousEnd.isAfter(start)) previousEnd = start;
    return PeriodRange(
      period: period,
      start: start,
      end: end,
      previousStart: previousStart,
      previousEnd: previousEnd,
    );
  }

  DateTime get lastDay => DateTime(end.year, end.month, end.day - 1);

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);
  bool previousContains(DateTime d) =>
      !d.isBefore(previousStart) && d.isBefore(previousEnd);
}

/// Whole percent change from [before] to [now]; null when there is nothing to
/// compare with.
int? percentChange(int now, int before) =>
    before <= 0 ? null : ((now - before) * 100 / before).round();

import 'package:finance_tracker/core/format.dart';
import 'package:finance_tracker/core/spending.dart';
import 'package:finance_tracker/models/recurring_payment.dart';
import 'package:finance_tracker/models/transaction.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 12, 23, 14);

RecurringPayment bill(double amount, DateTime due,
        {String account = 'daily',
        RecurringCadence cadence = RecurringCadence.monthly,
        bool active = true}) =>
    RecurringPayment(
        id: 'r', userId: 'u', name: 'b', amount: amount, accountId: account,
        cadence: cadence, nextDue: due, active: active);

Transaction tx(double amount, DateTime at,
        {String account = 'daily',
        String? category = 'food',
        TxDirection direction = TxDirection.debit,
        TxSource source = TxSource.manual,
        double? own}) =>
    Transaction(
        id: 't', userId: 'u', accountId: account, amount: amount,
        direction: direction, category: category, source: source,
        isSplit: own != null, ownShare: own, occurredAt: at);

void main() {
  group('format', () {
    test('Indian grouping, always two decimals', () {
      expect(money(13600000), '₹1,36,000.00');
      expect(money(-50), '−₹0.50');
      expect(money(99900), '₹999.00');
      expect(money(1234567890), '₹1,23,45,678.90');
      expect(signedMoney(50000, credit: false), '−₹500.00');
      expect(chartMoneyShort(2486000), '₹24.9k');
    });
    test('day names', () {
      expect(dayHeading(DateTime(2026, 12, 23, 1), now: now), 'Today');
      expect(dayHeading(DateTime(2026, 12, 21), now: now), 'Monday 21 December');
      expect(dueText(DateTime(2026, 12, 27), now: now), 'In 4 days, 27 December');
    });
  });

  group('safe to spend', () {
    SafeToSpend safe(int balance, List<RecurringPayment> bills, [DateTime? at]) =>
        SafeToSpend.of(
            accountBalancePaise: balance,
            accountId: 'daily',
            payments: bills,
            now: at ?? now);

    test('the worked example in the design', () {
      final s = safe(1845250, [
        bill(8000, DateTime(2026, 12, 30)),
        bill(349, DateTime(2026, 12, 27)),
        bill(1915, DateTime(2026, 12, 28), account: 'business'),
        bill(119, DateTime(2027, 1, 21)),
        bill(500, DateTime(2026, 12, 28), active: false),
      ]);
      expect(s.bills.map((b) => b.paise), [34900, 800000]);
      expect(s.leftPaise, 1010350);
      expect(s.daysLeft, 9);
      expect(s.perDayPaise, 112261);
    });
    test('an overdue monthly bill counts once', () {
      final s = safe(100000, [bill(100, DateTime(2026, 10, 5))]);
      expect(s.billsPaise, 10000);
    });
    test('a weekly bill counts once per due date left', () {
      final s = safe(100000,
          [bill(100, DateTime(2026, 12, 24), cadence: RecurringCadence.weekly)]);
      expect(s.bills.map((b) => b.due.day), [24, 31]);
    });
    test('bills above the balance give zero, not a negative', () {
      final s = safe(1000, [bill(100, DateTime(2026, 12, 31))]);
      expect(s.isShort, isTrue);
      expect(s.perDayPaise, 0);
    });
    test('last day of the month', () {
      expect(safe(1000, [], DateTime(2026, 12, 31)).perDayPaise, 1000);
    });
  });

  test('spending is my share, without income, transfers and corrections', () {
    final txs = [
      tx(500, now, own: 100),
      tx(200, now, category: 'transport'),
      tx(2000, now, category: 'transfer'),
      tx(50, now, category: 'adjustment', source: TxSource.adjustment),
      tx(900, now, direction: TxDirection.credit),
    ];
    expect(totalSpent(txs), 30000);
    expect(spentByCategory(txs), {'food': 10000, 'transport': 20000});
    final week = lastSevenDays(txs, now);
    expect(week.length, 7);
    expect(week.first.$1, DateTime(2026, 12, 17));
    expect(week.last, (DateTime(2026, 12, 23), 30000));
  });

  test('no-spend days: only own spending from Daily breaks one', () {
    final days = noSpendDays([
      tx(100, DateTime(2026, 12, 1)),
      tx(100, DateTime(2026, 12, 2), account: 'business'),
      tx(100, DateTime(2026, 12, 3), category: 'transfer'),
      tx(100, DateTime(2026, 12, 4), own: 0),
    ], accountId: 'daily', month: DateTime(2026, 12), now: now);
    expect(days.contains(1), isFalse);
    expect(days.containsAll([2, 3, 4, 22]), isTrue);
    expect(days.contains(23), isFalse, reason: 'today is not over');
    expect(days.length, 21);
  });

  group('periods', () {
    test('month compares the same days', () {
      final r = PeriodRange.of(InsightPeriod.month, now);
      expect(r.start, DateTime(2026, 12));
      expect(r.end, DateTime(2026, 12, 24));
      expect(r.previousStart, DateTime(2026, 11));
      expect(r.previousEnd, DateTime(2026, 11, 24));
    });
    test('31 March stops at the end of February', () {
      final r = PeriodRange.of(InsightPeriod.month, DateTime(2027, 3, 31));
      expect(r.previousEnd, DateTime(2027, 3));
    });
    test('week starts on Monday, quarter and custom', () {
      expect(PeriodRange.of(InsightPeriod.week, now).start,
          DateTime(2026, 12, 21));
      expect(PeriodRange.of(InsightPeriod.quarter, now).start,
          DateTime(2026, 10));
      final c = PeriodRange.of(InsightPeriod.custom, now,
          from: DateTime(2026, 12, 10), to: DateTime(2026, 12, 19));
      expect(c.previousStart, DateTime(2026, 11, 30));
      expect(c.previousEnd, DateTime(2026, 12, 10));
    });
    test('percent change', () {
      expect(percentChange(88, 100), -12);
      expect(percentChange(10, 0), isNull);
    });
  });
}

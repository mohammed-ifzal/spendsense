import 'package:finance_tracker/models/category_budget.dart';
import 'package:finance_tracker/models/recurring_payment.dart';
import 'package:finance_tracker/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

RecurringPayment bill(DateTime due, {bool active = true}) => RecurringPayment(
    id: 'r', userId: 'u', name: 'Room rent', amount: 8000,
    cadence: RecurringCadence.monthly, nextDue: due, active: active);

void main() {
  test('9 am the day before and on the day', () {
    final r = billReminders([bill(DateTime(2027, 1, 1))], DateTime(2026, 12, 23, 14));
    expect(r.map((e) => e.at), [DateTime(2026, 12, 31, 9), DateTime(2027, 1, 1, 9)]);
    expect(r.first.title, 'Room rent is due tomorrow');
    expect(r.first.body, '₹8,000.00');
    expect(r.map((e) => e.id).toSet().length, 2);
  });
  test('past times and stopped bills are left out', () {
    final now = DateTime(2026, 12, 23, 14);
    expect(billReminders([bill(DateTime(2026, 12, 24))], now).length, 1);
    expect(billReminders([bill(DateTime(2026, 12, 23))], now), isEmpty);
    expect(billReminders([bill(DateTime(2027, 1, 5), active: false)], now), isEmpty);
  });
  test('a budget counts from exactly 90%', () {
    const b = CategoryBudget(id: 'b', userId: 'u', category: 'food', monthlyAmount: 1000);
    expect(budgetsNearLimit([b], {'food': 89999}), isEmpty);
    expect(budgetsNearLimit([b], {'food': 90000}), {'food'});
  });
}

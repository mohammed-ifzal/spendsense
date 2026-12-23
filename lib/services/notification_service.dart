import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/app_events.dart';
import '../core/format.dart';
import '../core/money.dart';
import '../core/spending.dart';
import '../models/category_budget.dart';
import '../models/recurring_payment.dart';
import '../models/transaction.dart';
import '../theme/categories.dart';

/// One bill reminder to schedule.
class BillReminder {
  final int id;
  final DateTime at;
  final String title;
  final String body;
  const BillReminder(this.id, this.at, this.title, this.body);
}

/// 9 am on the day before and on the day, for each active bill. Times already
/// past are left out.
List<BillReminder> billReminders(
    Iterable<RecurringPayment> payments, DateTime now) {
  final out = <BillReminder>[];
  for (final p in payments.where((p) => p.active)) {
    final amount = money(paiseFromDouble(p.amount));
    for (final (before, word) in [(1, 'tomorrow'), (0, 'today')]) {
      final due = p.nextDue;
      final at = DateTime(due.year, due.month, due.day - before, 9);
      if (at.isAfter(now)) {
        out.add(BillReminder(
            out.length, at, '${p.name} is due $word', amount));
      }
    }
  }
  return out;
}

/// Categories that have reached 90% of their budget.
Set<String> budgetsNearLimit(
    Iterable<CategoryBudget> budgets, Map<String, int> spent) {
  return {
    for (final b in budgets)
      if ((spent[b.category.trim().toLowerCase()] ?? 0) * 10 >=
          paiseFromDouble(b.monthlyAmount) * 9)
        b.category.trim().toLowerCase(),
  };
}

/// Local reminders only: nothing is sent from a server. Off until switched on
/// in Settings, which is also when Android asks for permission.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _billsKey = 'remind_bills';
  static const _budgetsKey = 'remind_budgets';

  /// "2026-12:food,shopping": who was already told about this month.
  static const _toldKey = 'budget_reminded';

  /// Budget alerts sit above every possible bill id.
  static const _budgetIdBase = 100000;

  final billsOn = ValueNotifier<bool>(false);
  final budgetsOn = ValueNotifier<bool>(false);

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      billsOn.value = prefs.getBool(_billsKey) ?? false;
      budgetsOn.value = prefs.getBool(_budgetsKey) ?? false;
      if (kIsWeb) return; // Browser preview: switches only.
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_tile_log_transaction'),
        ),
        onDidReceiveNotificationResponse: (_) =>
            currentTab.value = AppTab.plan,
      );
      _ready = true;
    } catch (e) {
      debugPrint('[NotificationService] init error: $e');
    }
  }

  Future<void> setBills(bool on) => _set(billsOn, _billsKey, on);
  Future<void> setBudgets(bool on) => _set(budgetsOn, _budgetsKey, on);

  Future<void> _set(ValueNotifier<bool> flag, String key, bool on) async {
    if (on && !await _allowed()) {
      showMessage(
          'Allow notifications for SpendSense in your phone’s settings first.',
          isError: true);
      return;
    }
    flag.value = on;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, on);
      if (!on && key == _billsKey && _ready) {
        await _plugin.cancelAllPendingNotifications();
      }
    } catch (e) {
      debugPrint('[NotificationService] set error: $e');
    }
    // Schedules, or takes stock of budgets already past 90%.
    if (on) notifyTransactionsChanged();
  }

  Future<bool> _allowed() async {
    if (!_ready) return kIsWeb;
    try {
      return await _android?.requestNotificationsPermission() ?? false;
    } catch (e) {
      debugPrint('[NotificationService] permission error: $e');
      return false;
    }
  }

  /// Brings reminders in line with the data. [monthTransactions] is this
  /// month's ledger.
  Future<void> sync({
    required List<RecurringPayment> payments,
    required List<CategoryBudget> budgets,
    required List<Transaction> monthTransactions,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAllPendingNotifications();
      final now = DateTime.now();
      if (billsOn.value) {
        for (final r in billReminders(payments, now)) {
          await _plugin.zonedSchedule(
            id: r.id,
            title: r.title,
            body: r.body,
            // A fixed instant, so no time zone database is needed.
            scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
            notificationDetails: _details('bills', 'Bills'),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      }
      await _checkBudgets(
          budgetsNearLimit(budgets, spentByCategory(monthTransactions)),
          budgets,
          spentByCategory(monthTransactions),
          now);
    } catch (e) {
      debugPrint('[NotificationService] sync error: $e');
    }
  }

  Future<void> _checkBudgets(Set<String> near, List<CategoryBudget> budgets,
      Map<String, int> spent, DateTime now) async {
    final prefs = await SharedPreferences.getInstance();
    if (!budgetsOn.value) {
      // Start from a clean slate when switched on again.
      await prefs.remove(_toldKey);
      return;
    }
    final month = '${now.year}-${now.month}:';
    final stored = prefs.getString(_toldKey);
    final told = stored != null && stored.startsWith(month)
        ? stored.substring(month.length).split(',').toSet()
        : <String>{};
    final fresh = near.difference(told);
    // Nothing stored means it was just switched on: only note what is
    // already past 90%, so there is no burst of old news.
    if (stored != null) {
      for (final b in budgets) {
        final key = b.category.trim().toLowerCase();
        if (!fresh.contains(key)) continue;
        final limit = paiseFromDouble(b.monthlyAmount);
        final used = spent[key] ?? 0;
        await _plugin.show(
          id: _budgetIdBase + categoryOrder(key) * 1000 + budgets.indexOf(b),
          title: used > limit
              ? '${categoryStyle(key).label} is over budget'
              : '${categoryStyle(key).label} has ${money(limit - used)} left',
          body: '${money(used)} of ${money(limit)} spent this month',
          notificationDetails: _details('budgets', 'Budgets'),
        );
      }
    }
    await prefs.setString(_toldKey, '$month${{...told, ...near}.join(',')}');
  }

  /// Signed out: nothing may remind about someone else's bills.
  Future<void> clear() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      await (await SharedPreferences.getInstance()).remove(_toldKey);
    } catch (e) {
      debugPrint('[NotificationService] clear error: $e');
    }
  }

  NotificationDetails _details(String id, String name) => NotificationDetails(
        android: AndroidNotificationDetails(
          id,
          name,
          // Amounts stay off the lock screen when it hides private content.
          visibility: NotificationVisibility.private,
          enableVibration: false,
        ),
      );
}

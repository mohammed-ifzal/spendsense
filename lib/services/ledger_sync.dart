import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/app_events.dart';
import '../core/money.dart';
import '../core/spending.dart';
import '../demo/demo_mode.dart';
import '../models/account.dart';
import 'notification_service.dart';
import 'supabase_service.dart';
import 'widget_service.dart';

/// Keeps what lives outside the app (reminders, home-screen widget) in line
/// with the ledger while someone is signed in.
class LedgerSync {
  LedgerSync._();

  static Timer? _timer;
  static bool _on = false;

  static void start() {
    if (_on || kIsWeb || Demo.active.value) return;
    _on = true;
    transactionsChanged.addListener(_soon);
    _soon();
  }

  static Future<void> stop() async {
    _on = false;
    _timer?.cancel();
    transactionsChanged.removeListener(_soon);
    await NotificationService.instance.clear();
    await WidgetService.instance.clear();
  }

  static void _soon() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), _run);
  }

  static Future<void> _run() async {
    final svc = SupabaseService.instance;
    final now = DateTime.now();
    try {
      final (accounts, balances, month, week, budgets, payments) = await (
        svc.getAccounts(),
        svc.getAccountBalances(),
        svc.getTransactionsForMonth(now),
        // Early in a month these reach back into the last one.
        svc.getTransactionsBetween(
          DateTime(now.year, now.month, now.day - 6),
          DateTime(now.year, now.month, now.day + 1),
        ),
        svc.getCategoryBudgets(),
        svc.getRecurringPayments(),
      ).wait;
      if (!_on) return;
      await NotificationService.instance.sync(
          payments: payments, budgets: budgets, monthTransactions: month);
      final spending = accounts.spending;
      final balance = balances[spending?.id];
      if (spending != null && balance != null) {
        await WidgetService.instance.sync(
          accountName: spending.displayName,
          balancePaise: paiseFromDouble(balance),
          leftPaise: SafeToSpend.of(
            accountBalancePaise: paiseFromDouble(balance),
            accountId: spending.id,
            payments: payments,
            now: now,
          ).leftPaise,
          weekPaise: [for (final (_, spent) in lastSevenDays(week, now)) spent],
        );
      }
    } catch (e) {
      // Offline: the next change, or the next start, tries again.
      debugPrint('[LedgerSync] error: $e');
    }
  }
}

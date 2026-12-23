import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/messages.dart';
import '../../models/account.dart';
import '../../models/parsed_transaction.dart';
import '../../models/recurring_payment.dart';
import '../../models/transaction.dart';
import '../../services/supabase_service.dart';
import '../../widgets/widgets.dart';
import '../transactions/transaction_form_screen.dart';

/// "Log payment": the normal entry form prefilled from the bill; once
/// saved, next_due moves on by one cadence. True when a payment was logged.
Future<bool> logRecurringPayment(
  BuildContext context,
  RecurringPayment payment,
  List<Account> accounts,
) async {
  if (accounts.isEmpty) return false;
  String? accountName;
  for (final a in accounts) {
    if (a.id == payment.accountId) accountName = a.name;
  }
  final result = await Navigator.of(context).push<Object?>(
    instantRoute(
      TransactionFormScreen(
        accounts: accounts,
        parsed: ParsedTransaction(
          amount: payment.amount,
          direction: TxDirection.debit,
          accountName: accountName,
          category: payment.category,
          note: payment.name,
          confidence: 'high',
        ),
      ),
    ),
  );
  if (result is! Transaction) return false;
  try {
    await SupabaseService.instance.markRecurringPaid(payment, result.id);
    notifyTransactionsChanged();
  } catch (e) {
    showMessage(
      'Payment saved, but the due date didn’t move: ${friendlyError(e)}',
      isError: true,
    );
  }
  return true;
}

/// Asks, then stops tracking the bill. Logged payments stay.
Future<void> stopBill(BuildContext context, RecurringPayment bill) async {
  final sure = await confirmSheet(
    context,
    title: 'Stop this bill?',
    message:
        '${bill.name} leaves your upcoming bills. '
        'Payments you already logged stay.',
    action: 'Stop bill',
  );
  if (!sure) return;
  try {
    await SupabaseService.instance.updateRecurringPayment(bill.id, {
      'active': false,
    });
    notifyTransactionsChanged();
  } catch (e) {
    showMessage('Couldn’t stop it: ${friendlyError(e)}', isError: true);
  }
}

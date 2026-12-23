import 'package:flutter/material.dart';

import '../core/app_events.dart';
import '../core/format.dart';
import '../core/messages.dart';
import '../models/person.dart';
import '../models/transaction.dart';
import '../widgets/sheets.dart';
import 'supabase_service.dart';

/// Asks, deletes, then offers Undo. True once the
/// entry is gone, so a screen showing it can close.
///
/// Undo is only offered when the entry can be put back faithfully: a plain
/// one, or a split whose shares are all open receivables. Rebuilding a settled
/// position could corrupt who owes what.
Future<bool> confirmAndDeleteEntry(BuildContext context, Transaction tx) async {
  final sure = await confirmSheet(
    context,
    title: 'Delete this entry?',
    message: '${entryTitle(tx)}, ${money(amountPaise(tx))}. '
        '${deleteWarning(isSplit: tx.isSplit, isRepayment: tx.category == 'repayment')}',
    action: 'Delete',
  );
  if (!sure) return false;
  try {
    // Always read the links: a repayment isn't flagged as a split. If they
    // can't be read, nothing is deleted.
    final links = await SupabaseService.instance.getTransactionPeople(tx.id);
    final canUndo = links.every((l) =>
        l.kind == SettleKind.share &&
        l.direction == SettleDirection.owesMe &&
        !l.settled);
    await SupabaseService.instance.deleteTransaction(tx.id);
    notifyTransactionsChanged();
    showMessage(
      'Deleted ${entryTitle(tx)}, ${money(amountPaise(tx))}',
      action: canUndo
          ? SnackBarAction(label: 'Undo', onPressed: () => _restore(tx, links))
          : null,
    );
    return true;
  } catch (e) {
    showMessage('Couldn’t delete it: ${friendlyError(e)}', isError: true);
    return false;
  }
}

/// Recreates the row under its old id, with its shares, in one call.
Future<void> _restore(Transaction tx, List<TransactionPersonLink> links) async {
  try {
    await SupabaseService.instance.saveTransaction(tx, people: [
      for (final l in links)
        SplitPersonInput(
          name: l.personName,
          amountPaise: l.amountPaise,
          direction: l.direction,
        ),
    ]);
    notifyTransactionsChanged();
  } catch (e) {
    showMessage('Couldn’t put it back: ${friendlyError(e)}', isError: true);
  }
}

/// Like [confirmAndDeleteEntry], for both sides of a transfer at once.
Future<bool> confirmAndDeleteTransfer(
    BuildContext context, Transfer transfer) async {
  final amount = money(amountPaise(transfer.out));
  final sure = await confirmSheet(
    context,
    title: 'Delete this transfer?',
    message: '$amount goes back to the account it came from.',
    action: 'Delete',
  );
  if (!sure) return false;
  try {
    await SupabaseService.instance.deleteTransfer(transfer);
    notifyTransactionsChanged();
    showMessage('Deleted the $amount transfer',
        action: SnackBarAction(
            label: 'Undo', onPressed: () => _restoreTransfer(transfer)));
    return true;
  } catch (e) {
    showMessage('Couldn’t delete it: ${friendlyError(e)}', isError: true);
    return false;
  }
}

Future<void> _restoreTransfer(Transfer transfer) async {
  try {
    await SupabaseService.instance.saveTransaction(transfer.out);
    await SupabaseService.instance.saveTransaction(transfer.into);
  } catch (e) {
    showMessage('Couldn’t put it all back: ${friendlyError(e)}', isError: true);
  }
  notifyTransactionsChanged();
}

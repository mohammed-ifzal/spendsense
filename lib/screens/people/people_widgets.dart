import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../models/person.dart';
import '../../services/supabase_service.dart';
import '../../widgets/widgets.dart';
import 'people_sheets.dart';

/// "Record repayment" and "Mark settled" for someone with an open balance.
/// Side by side, or stacked when the labels wouldn't fit.
class SettleActions extends StatelessWidget {
  final PersonSettlement settlement;
  const SettleActions(this.settlement, {super.key});

  @override
  Widget build(BuildContext context) {
    final record = PrimaryButton('Record repayment',
        onTap: () => showRepaymentSheet(context, settlement));
    final settle = OutlineButton('Mark settled',
        onTap: () => _markSettled(context, settlement));
    return LayoutBuilder(
      builder: (context, box) =>
          box.maxWidth >= MediaQuery.textScalerOf(context).scale(14) * 20
              ? ButtonPair(record, settle)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [record, const SizedBox(height: 12), settle],
                ),
    );
  }
}

Future<void> _markSettled(BuildContext context, PersonSettlement s) async {
  final amount = money(s.netPaise.abs());
  final owed = s.netPaise > 0
      ? '${s.name} owes you $amount'
      : 'you owe ${s.name} $amount';
  final sure = await confirmSheet(
    context,
    title: 'Mark settled?',
    message: 'This only clears the note that $owed. No balance changes.',
    action: 'Mark settled',
  );
  if (!sure) return;
  try {
    await SupabaseService.instance.settlePerson(s.personId);
    notifyTransactionsChanged();
  } catch (e) {
    showMessage('Couldn’t mark it settled: ${friendlyError(e)}', isError: true);
  }
}

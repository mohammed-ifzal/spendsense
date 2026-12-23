import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/transaction.dart';
import '../../services/entry_actions.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'entry_detail_screen.dart';

/// Money moved between two own accounts: one row here, two entries in the
/// ledger. Each side can still be opened and edited on its own.
class TransferScreen extends StatelessWidget {
  final Transfer transfer;
  final Map<String, String> accountNames;

  const TransferScreen(this.transfer, {super.key, required this.accountNames});

  @override
  Widget build(BuildContext context) {
    final from = accountNames[transfer.out.accountId] ?? 'your account';
    final to = accountNames[transfer.into.accountId] ?? 'your account';
    void open(Transaction tx) => openPage(context, EntryDetailScreen(tx: tx));
    return AppPage(
      title: 'Transfer',
      children: [
        const SizedBox(height: 4),
        Text(dayHeading(transfer.out.occurredAt), style: AppText.small),
        const SizedBox(height: 12),
        HeroAmount(amountPaise(transfer.out)),
        const SizedBox(height: 12),
        Text(
            'Moved from $from to $to. It isn’t spending or income.',
            style: AppText.support),
        const SizedBox(height: 20),
        AppCard(children: [
          TransactionRow(transfer.out,
              accountName: from, onTap: () => open(transfer.out)),
          TransactionRow(transfer.into,
              accountName: to, onTap: () => open(transfer.into)),
        ]),
        const SizedBox(height: AppSpace.section),
        AppCard(children: [
          ActionRow('Delete transfer',
              icon: Icons.delete_outline_rounded, onTap: () async {
            final gone = await confirmAndDeleteTransfer(context, transfer);
            if (gone && context.mounted) Navigator.pop(context);
          }),
        ]),
      ],
    );
  }
}

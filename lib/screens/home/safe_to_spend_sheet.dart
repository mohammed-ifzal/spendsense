import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/spending.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

Future<void> showSafeToSpendSheet(BuildContext context, SafeToSpend safe) {
  final days = safe.daysLeft == 1 ? '1 day' : '${safe.daysLeft} days';
  final now = DateTime.now();
  final monthEnd = DateTime(now.year, now.month + 1, 0);
  return showAppSheet<void>(
    context,
    title: 'How it’s worked out',
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Line('${safe.accountName} balance now', money(safe.balancePaise), first: true),
        for (final bill in safe.bills) ...[
          const AppDivider(),
          _Line(bill.payment.name, money(-bill.paise),
              note: 'Due ${dayMonth(bill.due)}'),
        ],
        const AppDivider(),
        _Line('Left for this month', money(safe.leftPaise), strong: true),
        const AppDivider(),
        _Line('Shared over $days', '${money(safe.perDayPaise)} a day',
            note: safe.daysLeft == 1 ? 'Today' : 'Today to ${dayMonth(monthEnd)}',
            strong: true),
        const SizedBox(height: 12),
        Text(
            'Only bills paid from ${safe.accountName} count. It updates whenever you add an entry.',
            style: AppText.support),
        const SizedBox(height: 20),
        PrimaryButton('Got it', onTap: () => Navigator.pop(ctx)),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  final String name;
  final String amount;
  final String? note;
  final bool strong;
  final bool first;

  const _Line(this.name, this.amount,
      {this.note, this.strong = false, this.first = false});

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: first ? 44 : 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name,
                          style: strong ? AppText.bodyStrong : AppText.body),
                      if (note != null) Text(note!, style: AppText.small),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(amount, style: AppText.bodyStrong),
              ],
            ),
          ),
        ),
      );
}

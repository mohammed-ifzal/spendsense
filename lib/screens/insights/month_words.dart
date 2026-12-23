import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_events.dart';
import '../../models/account.dart';
import '../../models/transaction.dart';
import '../../services/ai_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

/// "Explain December": the stored summary of the month, or a button to write
/// one.
class MonthWords extends StatefulWidget {
  final DateTime month;
  final String? stored;
  final List<Transaction> transactions;
  final List<Account> accounts;

  const MonthWords({
    super.key,
    required this.month,
    required this.stored,
    required this.transactions,
    required this.accounts,
  });

  @override
  State<MonthWords> createState() => _MonthWordsState();
}

class _MonthWordsState extends State<MonthWords> {
  /// Written in this session; kept even if saving it failed.
  String? _written;
  bool _busy = false;

  Future<void> _explain() async {
    final name = DateFormat('MMMM').format(widget.month);
    if (widget.transactions.isEmpty) {
      showMessage('Nothing logged in $name yet.');
      return;
    }
    setState(() => _busy = true);
    try {
      final summary = await AIService.instance.summarizeMonth(
        month: widget.month,
        transactions: widget.transactions,
        accounts: widget.accounts,
      );
      if (summary == null) {
        showMessage('Couldn’t write the summary right now.', isError: true);
        return;
      }
      if (mounted) setState(() => _written = summary);
      try {
        await SupabaseService.instance
            .saveMonthlySummary(widget.month, summary)
            .timeout(const Duration(seconds: 20));
      } catch (e) {
        showMessage('Couldn’t save this summary.', isError: true);
      }
    } on AiUnavailable catch (e) {
      showMessage(e.message);
    } catch (e) {
      showMessage('Couldn’t write the summary right now.', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _written ?? widget.stored;
    final name = DateFormat('MMMM').format(widget.month);
    return AppCard.box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            summary ??
                'A short, plain summary of $name so far, from your own entries.',
            style: summary == null ? AppText.support : AppText.body,
          ),
          const SizedBox(height: 14),
          OutlineButton(summary == null ? 'Explain $name' : 'Write it again',
              busy: _busy, onTap: _explain),
        ],
      ),
    );
  }
}

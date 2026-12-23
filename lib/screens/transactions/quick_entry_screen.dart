import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../models/account.dart';
import '../../models/parsed_transaction.dart';
import '../../models/transaction.dart';
import '../../services/ai_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'multi_entry_confirm_screen.dart';
import 'transaction_form_screen.dart';

/// Add: write what happened, the way you'd say it. Opened by the Add button,
/// the Quick Settings Tile and the widget. Whatever Claude makes of it is
/// only ever a draft to check; nothing is saved from here.
class QuickEntryScreen extends StatefulWidget {
  final List<Account> accounts;

  const QuickEntryScreen({super.key, required this.accounts});

  @override
  State<QuickEntryScreen> createState() => _QuickEntryScreenState();
}

class _QuickEntryScreenState extends State<QuickEntryScreen> {
  final _text = TextEditingController();
  bool _parsing = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _parse() async {
    if (_parsing) return;
    final text = _text.text.trim();
    if (text.isEmpty) return _openForm();

    setState(() => _parsing = true);
    List<ParsedTransaction>? parsed;
    String? unavailable;
    try {
      parsed = await AIService.instance.parseTransactions(text);
    } on AiUnavailable catch (e) {
      unavailable = e.message;
    } catch (_) {
      // Handled like a failed parse.
    }
    if (!mounted) return;
    setState(() => _parsing = false);

    // Never drop what was typed: a failed parse, no payment found
    // or a single guess opens the form with the text in the note.
    if (parsed == null ||
        parsed.isEmpty ||
        (parsed.length == 1 && parsed.first.isLowConfidence)) {
      showMessage(unavailable ??
          (parsed != null && parsed.isEmpty
              ? 'No payment found in that. If someone paid for you, note it '
                  'under People, “I owe someone”.'
              : 'Couldn’t work that out. Fill in the details below.'));
      _openForm(
        parsed: ParsedTransaction(
          direction: parsed?.firstOrNull?.direction ?? TxDirection.debit,
          note: text,
        ),
        rawText: text,
      );
    } else if (parsed.length == 1) {
      _openForm(parsed: parsed.first, rawText: text);
    } else {
      Navigator.pushReplacement(
        context,
        instantRoute<Object?>(MultiEntryConfirmScreen(
          accounts: widget.accounts,
          parsed: parsed,
          rawText: text,
        )),
      );
    }
  }

  void _openForm({ParsedTransaction? parsed, String? rawText}) {
    Navigator.pushReplacement(
      context,
      instantRoute<Object?>(TransactionFormScreen(
        accounts: widget.accounts,
        parsed: parsed,
        rawText: rawText,
      )),
    );
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'Add',
        lead: PageLead.close,
        children: [
          Text('Write what happened, the way you’d say it.',
              style: AppText.body.copyWith(color: AppColors.muted)),
          const SizedBox(height: 12),
          Semantics(
            label: 'What happened',
            child: TextField(
              controller: _text,
              autofocus: true,
              readOnly: _parsing,
              minLines: 3,
              maxLines: 6,
              style: AppText.entry,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _parse(),
              decoration: const InputDecoration(
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
              'Several payments in one go is fine. You check everything '
              'before it’s saved.',
              style: AppText.small),
          const SizedBox(height: 24),
          ButtonPair(
            OutlineButton('Use a form',
                onTap: _parsing ? null : () => _openForm()),
            PrimaryButton('Continue', busy: _parsing, onTap: _parse),
          ),
        ],
      );
}

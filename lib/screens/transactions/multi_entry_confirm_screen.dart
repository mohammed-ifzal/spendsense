import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../models/account.dart';
import '../../models/parsed_transaction.dart';
import '../../models/transaction.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';
import 'entry_draft.dart';
import 'entry_parts.dart';

/// Check and save for several entries from one sentence: a list where
/// one line at a time opens for editing, and one Save for all of them.
///
/// Splits keep their own share; people are added later by editing the saved
/// entry.
class MultiEntryConfirmScreen extends StatefulWidget {
  final List<Account> accounts;
  final List<ParsedTransaction> parsed;
  final String rawText;

  const MultiEntryConfirmScreen({
    super.key,
    required this.accounts,
    required this.parsed,
    required this.rawText,
  });

  @override
  State<MultiEntryConfirmScreen> createState() =>
      _MultiEntryConfirmScreenState();
}

class _MultiEntryConfirmScreenState extends State<MultiEntryConfirmScreen> {
  late final List<EntryDraft> _drafts =
      EntryDraft.fromParsed(widget.parsed, widget.accounts);

  /// The line open for editing: at first, one that still needs something.
  late EntryDraft? _open =
      _drafts.where((d) => d.problem != null).firstOrNull;
  String? _error;
  bool _saving = false;
  bool _saved = false;

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  void _remove(EntryDraft d) {
    if (_drafts.length == 1) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _drafts.remove(d);
      _open = null;
      _error = null;
    });
    // Its fields may still be on screen this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => d.dispose());
  }

  void _close(EntryDraft d) {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = d.problem;
      if (_error == null) _open = null;
    });
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    final wrong = _drafts.where((d) => d.problem != null).firstOrNull;
    if (wrong != null) {
      setState(() {
        _open = wrong;
        _error = wrong.problem;
      });
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final uid = SupabaseService.instance.currentUserId;
      if (uid == null) throw Exception('you are signed out.');
      // All or nothing.
      await SupabaseService.instance.saveTransactions([
        for (final d in _drafts)
          ...d.toTransactions(userId: uid, rawText: widget.rawText),
      ]);
      notifyTransactionsChanged();
      if (!mounted) return;
      setState(() => _saved = true);
      await savedPause();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Nothing was saved: ${friendlyError(e)}';
        });
      }
    }
  }

  String _accountName(String id) =>
      widget.accounts.firstWhere((a) => a.id == id).displayName;

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'Check and save',
        lead: PageLead.close,
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null) ...[
              InlineNote(_error!),
              const SizedBox(height: 12),
            ],
            PrimaryButton(_drafts.length == 1 ? 'Save' : 'Save all',
                busy: _saving && !_saved, done: _saved, onTap: _save),
          ],
        ),
        children: [
          Text('You wrote: ${widget.rawText}', style: AppText.support),
          const SizedBox(height: 16),
          AppCard(children: [
            for (final d in _drafts)
              KeyedSubtree(
                key: ObjectKey(d),
                child: d == _open ? _editor(d) : _line(d),
              ),
          ]),
          if (_drafts.any((d) => d.isTransfer)) ...[
            const SizedBox(height: 14),
            const Text(
                'A transfer is saved as two entries, one in each account. It '
                'doesn’t count as spending.',
                style: AppText.small),
          ],
        ],
      );

  Widget _line(EntryDraft d) {
    final credit = d.direction == TxDirection.credit;
    final paise = d.amountPaise;
    final note = d.note.text.trim();
    return ListRow(
      leading: d.isTransfer
          ? const IconTile(Icons.swap_horiz_rounded)
          : CategoryTile(d.category),
      title: d.isTransfer
          ? '${_accountName(d.accountId)} → ${_accountName(d.toAccountId!)}'
          : note.isNotEmpty
              ? note
              : categoryStyle(d.category).label,
      subtitle: d.isTransfer
          ? 'Transfer'
          : '${categoryStyle(d.category).label}, ${_accountName(d.accountId)}',
      amount: paise == null
          ? 'Add amount'
          : d.isTransfer
              ? money(paise)
              : signedMoney(paise, credit: credit),
      amountColor: paise == null
          ? AppColors.accent
          : credit
              ? AppColors.income
              : AppColors.text,
      trailing: const Icon(Icons.edit_outlined,
          size: 18, color: AppColors.muted, semanticLabel: 'Edit'),
      onTap: _saving
          ? null
          : () => setState(() {
                _open = d;
                _error = null;
              }),
    );
  }

  Widget _editor(EntryDraft d) {
    const gap = SizedBox(height: 12);
    Widget pair(Widget a, Widget b) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: 12),
            Expanded(child: b),
          ],
        );
    Widget account(String label, String id, ValueChanged<String> onPick) =>
        Field(
          label,
          child: PickerBox(_accountName(id), onTap: () async {
            final picked = await pickOption(context,
                title: label,
                selected: id,
                options: {
                  for (final a in widget.accounts) a.id: a.displayName,
                });
            if (picked != null && mounted) setState(() => onPick(picked));
          }),
        );
    final amount = AppTextField(
      label: 'Amount',
      controller: d.amount,
      isMoney: true,
      autofocus: true,
      onChanged: (_) => setState(() => _error = null),
    );
    final date = Field(
      'Date',
      child: PickerBox(dayShort(d.occurredAt), onTap: () async {
        final p = await pickDate(context, initial: d.occurredAt);
        if (p == null || !mounted) return;
        setState(() => d.occurredAt = DateTime(p.year, p.month, p.day,
            d.occurredAt.hour, d.occurredAt.minute));
      }),
    );
    final note = d.note.text.trim();
    final out = d.direction == TxDirection.debit;

    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              d.isTransfer
                  ? const IconTile(Icons.swap_horiz_rounded)
                  : CategoryTile(d.category),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    d.isTransfer
                        ? 'Transfer'
                        : note.isEmpty
                            ? categoryStyle(d.category).label
                            : note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong),
              ),
              TextLink('Done', onTap: () => _close(d)),
            ],
          ),
          gap,
          if (d.isTransfer) ...[
            pair(
              account('From', d.accountId, (v) => d.accountId = v),
              account('To', d.toAccountId!, (v) => d.toAccountId = v),
            ),
            gap,
            pair(amount, date),
          ] else ...[
            AppTextField(
              label: 'Note',
              controller: d.note,
              capitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
            gap,
            pair(amount,
                account('Account', d.accountId, (v) => d.accountId = v)),
            gap,
            pair(
              Field(
                'Category',
                child: PickerBox(categoryStyle(d.category).label,
                    onTap: () async {
                  final c = await pickCategory(context, selected: d.category);
                  if (c != null && mounted) {
                    setState(() => d.category = c.isEmpty ? null : c);
                  }
                }),
              ),
              date,
            ),
            if (d.isSplit) ...[
              gap,
              AppTextField(
                label: 'Your share of this split',
                controller: d.ownShare,
                isMoney: true,
                support: 'Leave it empty to count the full amount. You can '
                    'add who shared it after saving.',
              ),
            ],
          ],
          Row(
            children: [
              TextLink('Remove this entry',
                  muted: true, onTap: () => _remove(d)),
              const Spacer(),
              if (!d.isTransfer)
                TextLink(out ? 'Make it money in' : 'Make it money out',
                    muted: true,
                    onTap: () => setState(() => d.direction =
                        out ? TxDirection.credit : TxDirection.debit)),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../models/account.dart';
import '../../models/recurring_payment.dart';
import '../../models/transaction.dart';
import '../../services/supabase_service.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';

enum BillAction { pay, edit, stop }

String cadenceLabel(RecurringCadence c) => switch (c) {
      RecurringCadence.weekly => 'Weekly',
      RecurringCadence.monthly => 'Monthly',
      RecurringCadence.yearly => 'Yearly',
    };

/// One bill's details; returns what to do with it.
Future<BillAction?> showBillDetails(
        BuildContext context, RecurringPayment bill, String? account) =>
    showAppSheet<BillAction>(
      context,
      title: bill.name,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyValueRow('Amount', money(paiseFromDouble(bill.amount))),
          const AppDivider(),
          KeyValueRow('Account', account ?? 'None'),
          const AppDivider(),
          KeyValueRow('Category', categoryStyle(bill.category).label),
          const AppDivider(),
          KeyValueRow('How often', cadenceLabel(bill.cadence)),
          const AppDivider(),
          KeyValueRow('Next due', dayMonth(bill.nextDue)),
          const SizedBox(height: 20),
          PrimaryButton('Log payment',
              onTap: () => Navigator.pop(ctx, BillAction.pay)),
          const SizedBox(height: 12),
          ButtonPair(
            OutlineButton('Stop this bill',
                onTap: () => Navigator.pop(ctx, BillAction.stop)),
            OutlineButton('Edit',
                onTap: () => Navigator.pop(ctx, BillAction.edit)),
          ),
        ],
      ),
    );

/// Adds a bill, edits [existing], or starts one from an entry ([from]).
/// True when saved.
Future<bool> showBillSheet(BuildContext context,
        {RecurringPayment? existing, Transaction? from}) async =>
    await showAppSheet<bool>(
      context,
      title: existing == null ? 'New bill' : 'Edit bill',
      builder: (_) => _BillForm(existing: existing, from: from),
    ) ??
    false;

class _BillForm extends StatefulWidget {
  final RecurringPayment? existing;
  final Transaction? from;

  const _BillForm({this.existing, this.from});

  @override
  State<_BillForm> createState() => _BillFormState();
}

class _BillFormState extends State<_BillForm> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late List<Account> _accounts = SupabaseService.instance.lastAccounts;
  String? _accountId;
  String? _category;
  RecurringCadence _cadence = RecurringCadence.monthly;
  late DateTime _nextDue;
  bool _saving = false;
  String? _nameError;
  String? _amountError;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final from = widget.from;
    _name = TextEditingController(
        text: ex?.name ?? from?.note ?? from?.category ?? '');
    final amount = ex?.amount ?? from?.amount;
    _amount = TextEditingController(
        text: amount == null ? '' : moneyInput(paiseFromDouble(amount)));
    _category = ex?.category ?? from?.category;
    _accountId = ex?.accountId ?? from?.accountId;
    _cadence = ex?.cadence ?? RecurringCadence.monthly;
    // From an entry: the next one is a cadence away.
    _nextDue = ex?.nextDue ??
        (from != null
            ? RecurringPayment.advance(from.occurredAt, _cadence)
            : DateTime.now());
    if (_accounts.isEmpty) _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    try {
      final accounts = await SupabaseService.instance
          .getAccounts()
          .timeout(const Duration(seconds: 20));
      if (mounted) setState(() => _accounts = accounts);
    } catch (e) {
      if (mounted) {
        setState(() =>
            _saveError = 'Couldn’t load your accounts: ${friendlyError(e)}');
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final picked = await pickOption<String>(
      context,
      title: 'Category',
      options: {
        '': 'No category',
        for (final c in {...kCategories, ?_category})
          c: categoryStyle(c).label,
      },
      selected: _category ?? '',
    );
    if (picked != null && mounted) {
      setState(() => _category = picked.isEmpty ? null : picked);
    }
  }

  Future<void> _pickDue() async {
    final today = dateOnly(DateTime.now());
    final first = today.subtract(const Duration(days: 365));
    final last = today.add(const Duration(days: 730));
    final picked = await pickDate(
      context,
      initial: _nextDue.isBefore(first)
          ? first
          : (_nextDue.isAfter(last) ? last : _nextDue),
      first: first,
      last: last,
    );
    if (picked != null && mounted) setState(() => _nextDue = picked);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final paise = paiseFromText(_amount.text);
    setState(() {
      _nameError = name.isEmpty ? 'Name the bill.' : null;
      _amountError =
          paise == null || paise <= 0 ? 'Enter an amount above zero.' : null;
      _saveError = null;
    });
    if (_nameError != null || _amountError != null) return;
    setState(() => _saving = true);
    final amount = rupeesFromPaise(paise!);
    final category = _category?.trim().toLowerCase();
    final existing = widget.existing;
    try {
      if (existing != null) {
        await SupabaseService.instance.updateRecurringPayment(existing.id, {
          'name': name,
          'amount': amount,
          'account_id': _accountId,
          'category': category,
          'cadence': _cadence.name,
          'next_due': dateOnly(_nextDue).toIso8601String().split('T').first,
          // A newly chosen date re-anchors the schedule's day of month.
          if (!DateUtils.isSameDay(_nextDue, existing.nextDue))
            'anchor_day': _nextDue.day,
        });
      } else {
        await SupabaseService.instance.createRecurringPayment(
          name: name,
          amount: amount,
          accountId: _accountId,
          category: category,
          cadence: _cadence,
          nextDue: _nextDue,
        );
      }
      notifyTransactionsChanged();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = 'Couldn’t save it: ${friendlyError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Name',
            controller: _name,
            hint: 'Room rent',
            error: _nameError,
            capitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Amount',
            controller: _amount,
            isMoney: true,
            error: _amountError,
          ),
          const SizedBox(height: 16),
          Field(
            'Usually paid from',
            child: ChipWrap(children: [
              for (final a in _accounts)
                AppChip(a.displayName,
                    selected: a.id == _accountId,
                    onTap: () => setState(() => _accountId = a.id)),
              AppChip('None',
                  selected: _accountId == null,
                  onTap: () => setState(() => _accountId = null)),
            ]),
          ),
          const SizedBox(height: 11),
          Field(
            'Category',
            child: PickerBox(
              _category == null
                  ? 'No category'
                  : categoryStyle(_category).label,
              onTap: _pickCategory,
            ),
          ),
          const SizedBox(height: 16),
          Field(
            'How often',
            child: SegmentedToggle<RecurringCadence>(
              options: {
                for (final c in RecurringCadence.values) c: cadenceLabel(c),
              },
              selected: _cadence,
              onChanged: (c) => setState(() => _cadence = c),
            ),
          ),
          const SizedBox(height: 16),
          Field(
            'Next due',
            child: PickerBox(dayMonth(_nextDue),
                icon: Icons.calendar_today_outlined, onTap: _pickDue),
          ),
          if (_saveError != null) ...[
            const SizedBox(height: 12),
            InlineNote(_saveError!),
          ],
          const SizedBox(height: 20),
          ButtonPair(
            OutlineButton('Cancel', onTap: () => Navigator.pop(context)),
            PrimaryButton('Save', onTap: _save, busy: _saving),
          ),
        ],
      );
}

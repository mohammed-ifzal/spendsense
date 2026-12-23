import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../models/account.dart';
import '../../models/person.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

/// Records money paid back, either way. True when saved.
Future<bool> showRepaymentSheet(
        BuildContext context, PersonSettlement settlement) async =>
    await showAppSheet<bool>(
      context,
      title: 'Record repayment',
      builder: (_) => _Repayment(settlement),
    ) ??
    false;

/// Notes that someone paid for me. No transaction. True when saved.
Future<bool> showOweSomeoneSheet(BuildContext context) async =>
    await showAppSheet<bool>(
      context,
      title: 'I owe someone',
      builder: (_) => const _OweSomeone(),
    ) ??
    false;

class _Repayment extends StatefulWidget {
  final PersonSettlement settlement;
  const _Repayment(this.settlement);

  @override
  State<_Repayment> createState() => _RepaymentState();
}

class _RepaymentState extends State<_Repayment> {
  late final _amount = TextEditingController(
      text: moneyInput(widget.settlement.netPaise.abs()));
  List<Account> _accounts = SupabaseService.instance.lastAccounts;
  String? _accountId;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _amount.addListener(_changed);
    if (_accounts.isEmpty) {
      _loadAccounts();
    } else {
      _accountId = _usual(_accounts);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _changed() => setState(() => _saveError = null);

  String? _usual(List<Account> accounts) =>
      (accounts.spending ?? accounts.firstOrNull)?.id;

  Future<void> _loadAccounts() async {
    try {
      final accounts = await SupabaseService.instance
          .getAccounts()
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _accountId = _usual(accounts);
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            _saveError = 'Couldn’t load your accounts: ${friendlyError(e)}');
      }
    }
  }

  Future<void> _save(int paise) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await SupabaseService.instance.recordRepayment(
        settlement: widget.settlement,
        accountId: _accountId!,
        amountPaise: paise,
      );
      notifyTransactionsChanged();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = 'Couldn’t record it: ${friendlyError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.settlement.name;
    final theyPay = widget.settlement.netPaise > 0;
    final owed = widget.settlement.netPaise.abs();
    final paise = paiseFromText(_amount.text);
    final valid = paise != null && paise > 0 && paise <= owed;
    final account =
        _accounts.where((a) => a.id == _accountId).firstOrNull?.displayName;
    final label = theyPay ? 'Amount $name paid you' : 'Amount you paid $name';

    String? sentence;
    if (valid && account != null) {
      final effect = theyPay
          ? 'Adds ${money(paise)} to $account'
          : 'Takes ${money(paise)} from $account';
      if (paise == owed) {
        sentence = '$effect and clears what '
            '${theyPay ? '$name owes' : 'you owe $name'}. '
            'Enter less if it’s part of it.';
      } else {
        final rest = money(owed - paise);
        sentence = theyPay
            ? '$effect. $name will still owe $rest.'
            : '$effect. You’ll still owe $name $rest.';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: AppText.small),
        HeroAmountField(controller: _amount, label: label),
        if (!valid)
          InlineNote(paise != null && paise > owed
              ? 'That’s more than the ${money(owed)} owed.'
              : 'Enter an amount above zero.'),
        const SizedBox(height: 16),
        Field(
          theyPay ? 'Received into' : 'Paid from',
          child: ChipWrap(children: [
            for (final a in _accounts)
              AppChip(a.displayName,
                  selected: a.id == _accountId,
                  onTap: () => setState(() => _accountId = a.id)),
          ]),
        ),
        const SizedBox(height: 15),
        if (sentence != null) Text(sentence, style: AppText.support),
        if (_saveError != null) InlineNote(_saveError!),
        const SizedBox(height: 20),
        ButtonPair(
          OutlineButton('Cancel', onTap: () => Navigator.pop(context)),
          PrimaryButton(
            valid ? 'Record ${money(paise)}' : 'Record',
            onTap: valid && _accountId != null ? () => _save(paise) : null,
            busy: _saving,
          ),
        ),
      ],
    );
  }
}

class _OweSomeone extends StatefulWidget {
  const _OweSomeone();

  @override
  State<_OweSomeone> createState() => _OweSomeoneState();
}

class _OweSomeoneState extends State<_OweSomeone> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  List<Person> _people = const [];
  bool _saving = false;
  String? _nameError;
  String? _amountError;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _loadPeople();
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadPeople() async {
    try {
      final people = await SupabaseService.instance
          .getPeople()
          .timeout(const Duration(seconds: 20));
      if (mounted) setState(() => _people = people);
    } catch (_) {
      // The name can still be typed.
    }
  }

  Future<void> _save() async {
    var name = _name.text.trim();
    final paise = paiseFromText(_amount.text);
    setState(() {
      _nameError = name.isEmpty ? 'Say who you owe.' : null;
      _amountError =
          paise == null || paise <= 0 ? 'Enter an amount above zero.' : null;
      _saveError = null;
    });
    if (_nameError != null || _amountError != null) return;
    // "meera" typed for Meera must not make a second person.
    for (final p in _people) {
      if (p.name.toLowerCase() == name.toLowerCase()) name = p.name;
    }
    setState(() => _saving = true);
    try {
      await SupabaseService.instance.createStandalonePayable(
          name: name, amountPaise: paise!, note: _note.text);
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
            label: 'Who',
            controller: _name,
            hint: 'Their name',
            error: _nameError,
            capitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
          ),
          if (_people.isNotEmpty)
            ChipWrap(children: [
              for (final p in _people)
                AppChip(p.name,
                    selected: _name.text == p.name,
                    onTap: () => setState(() => _name.text = p.name)),
            ]),
          const SizedBox(height: 11),
          AppTextField(
            label: 'Amount',
            controller: _amount,
            isMoney: true,
            error: _amountError,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'What for (optional)',
            controller: _note,
            hint: 'Cab to the airport',
            capitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 16),
          const Text('No balance changes until you pay them back.',
              style: AppText.support),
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

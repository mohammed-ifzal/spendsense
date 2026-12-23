import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../models/account.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

const _iconNames = {
  'wallet': 'Wallet',
  'work': 'Work',
  'savings': 'Savings',
  'home': 'Home',
  'school': 'School',
  'bag': 'Shopping bag',
  'card': 'Card',
  'cash': 'Cash',
  'bank': 'Bank',
  'star': 'Star',
  'cart': 'Cart',
};

class AccountEditScreen extends StatefulWidget {
  final Account account;

  const AccountEditScreen({super.key, required this.account});

  @override
  State<AccountEditScreen> createState() => _AccountEditScreenState();
}

class _AccountEditScreenState extends State<AccountEditScreen> {
  late final TextEditingController _name;
  late final TextEditingController _starting;
  late final TextEditingController _limit;
  late String _icon;

  /// Null until known: the starting balance can't be edited before that.
  bool? _hasEntries;
  bool _checkFailed = false;
  bool _saving = false;
  bool _correcting = false;
  String? _nameError;
  String? _startingError;
  String? _limitError;

  @override
  void initState() {
    super.initState();
    final a = widget.account;
    _name = TextEditingController(text: a.displayName);
    _starting = TextEditingController(
        text: a.startingBalance == 0
            ? ''
            : moneyInput(paiseFromDouble(a.startingBalance)));
    _limit = TextEditingController(
        text: a.monthlyLimit == null
            ? ''
            : moneyInput(paiseFromDouble(a.monthlyLimit!)));
    _icon = a.icon ?? kDefaultAccountIcon[a.name] ?? 'wallet';
    _checkEntries();
  }

  @override
  void dispose() {
    _name.dispose();
    _starting.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _checkEntries() async {
    if (_checkFailed) setState(() => _checkFailed = false);
    try {
      final has = await SupabaseService.instance
          .accountHasEntries(widget.account.id)
          .timeout(const Duration(seconds: 20));
      if (mounted) setState(() => _hasEntries = has);
    } catch (_) {
      if (mounted) setState(() => _checkFailed = true);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final editable = _hasEntries == false;
    final startingText = _starting.text.trim();
    final starting = startingText.isEmpty ? 0 : paiseFromText(startingText);
    final limitText = _limit.text.trim();
    final limit = limitText.isEmpty ? null : paiseFromText(limitText);
    setState(() {
      _nameError = name.isEmpty ? 'Name the account.' : null;
      _startingError =
          editable && starting == null ? 'Enter a valid amount.' : null;
      _limitError = limitText.isNotEmpty && (limit == null || limit <= 0)
          ? 'Enter an amount above zero, or leave it empty.'
          : null;
    });
    if (_nameError != null || _startingError != null || _limitError != null) {
      return;
    }
    setState(() => _saving = true);
    try {
      await SupabaseService.instance.updateAccount(widget.account.id, {
        'display_name': name,
        'icon': _icon,
        if (editable) 'starting_balance': rupeesFromPaise(starting!),
        'monthly_limit': limit == null ? null : rupeesFromPaise(limit),
      });
      notifyTransactionsChanged();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      showMessage('Couldn’t save it: ${friendlyError(e)}', isError: true);
    }
  }

  Future<void> _correctBalance() async {
    if (_correcting) return;
    _correcting = true;
    try {
      // Read the balance now: a stale or missing one would write a wrong
      // correction into the ledger.
      double? balance;
      try {
        balance = (await SupabaseService.instance
            .getAccountBalances()
            .timeout(const Duration(seconds: 20)))[widget.account.id];
      } catch (_) {
        // Reported below.
      }
      if (!mounted) return;
      if (balance == null) {
        showMessage('Couldn’t load the current balance. Try again.',
            isError: true);
        return;
      }
      final current = balance;
      final added = await showAppSheet<bool>(
        context,
        title: 'Correct the balance',
        builder: (_) =>
            _Correction(account: widget.account, current: current),
      );
      if (added == true && mounted) _checkEntries();
    } finally {
      _correcting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final icons = [
      ...kAccountIconChoices,
      if (!kAccountIconChoices.contains(_icon) &&
          kAccountIcons.containsKey(_icon))
        _icon,
    ];
    return AppPage(
      title: widget.account.displayName,
      footer: PrimaryButton('Save', onTap: _save, busy: _saving),
      children: [
        AppTextField(
          label: 'Name',
          controller: _name,
          error: _nameError,
          capitalization: TextCapitalization.sentences,
        ),
        const SizedBox(height: 20),
        Field(
          'Icon',
          child: Wrap(
            spacing: 8,
            children: [
              for (final key in icons)
                _IconChoice(
                  icon: kAccountIcons[key]!,
                  label: _iconNames[key] ?? key,
                  selected: key == _icon,
                  onTap: () => setState(() => _icon = key),
                ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        _startingBalance(),
        const SizedBox(height: 20),
        AppTextField(
          label: 'Warn me when I spend more than this in a month',
          controller: _limit,
          isMoney: true,
          error: _limitError,
          support: 'Only a warning. Leave it empty for no limit.',
        ),
        const SizedBox(height: 20),
        AppCard(children: [_CorrectionRow(onTap: _correctBalance)]),
      ],
    );
  }

  Widget _startingBalance() {
    const label = 'Balance when you started';
    if (_hasEntries == false) {
      return AppTextField(
        label: label,
        controller: _starting,
        isMoney: true,
        error: _startingError,
        support: 'Your balance is this plus every entry since.',
      );
    }
    return Field(
      label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                      money(paiseFromDouble(widget.account.startingBalance)),
                      style: AppText.bodyStrong),
                ),
                if (_hasEntries == true)
                  const Icon(Icons.lock_outline_rounded,
                      size: 18,
                      color: AppColors.muted,
                      semanticLabel: 'Locked'),
              ],
            ),
          ),
          if (_hasEntries == true) ...[
            const SizedBox(height: 4),
            Text(
              'Fixed now that ${widget.account.displayName} has entries. If the '
              'balance is off, use “Balance doesn’t match your bank?” below.',
              style: AppText.small,
            ),
          ] else if (_checkFailed)
            Align(
              alignment: Alignment.centerLeft,
              child: TextLink('Couldn’t check for entries. Try again',
                  onTap: _checkEntries),
            ),
        ],
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _IconChoice({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        selected: selected,
        label: label,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.card1,
                border: Border.all(
                    color: selected ? AppColors.accent : AppColors.line),
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
              child: Icon(icon,
                  size: 18,
                  color: selected ? AppColors.accent : AppColors.text),
            ),
          ),
        ),
      );
}

/// Like a ListRow, but the question wraps instead of being cut off.
class _CorrectionRow extends StatelessWidget {
  final VoidCallback onTap;
  const _CorrectionRow({required this.onTap});

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Balance doesn’t match your bank?',
                        style: AppText.bodyStrong),
                    Text('Enter the real figure and we add a visible correction',
                        style: AppText.small),
                  ],
                ),
              ),
              SizedBox(width: 12),
              RowChevron(),
            ],
          ),
        ),
      );
}

class _Correction extends StatefulWidget {
  final Account account;
  final double current;

  const _Correction({required this.account, required this.current});

  @override
  State<_Correction> createState() => _CorrectionState();
}

class _CorrectionState extends State<_Correction> {
  late final _actual = TextEditingController(
      text: moneyInput(paiseFromDouble(widget.current)));
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _actual.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final paise = paiseFromText(_actual.text);
    if (paise == null) {
      setState(() => _error = 'Enter a valid amount.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final added = await SupabaseService.instance.createBalanceAdjustment(
        accountId: widget.account.id,
        currentBalance: widget.current,
        actualBalance: rupeesFromPaise(paise),
      );
      if (added != null) notifyTransactionsChanged();
      showMessage(added == null
          ? 'That already matches, so nothing changed.'
          : 'Added a correction to ${widget.account.displayName}');
      if (mounted) Navigator.pop(context, added != null);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Couldn’t correct it: ${friendlyError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'SpendSense shows ${money(paiseFromDouble(widget.current))} in '
            '${widget.account.displayName}. What does your bank show?',
            style: AppText.support,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Real balance',
            controller: _actual,
            isMoney: true,
            autofocus: true,
            error: _error,
          ),
          const SizedBox(height: 20),
          ButtonPair(
            OutlineButton('Cancel', onTap: () => Navigator.pop(context)),
            PrimaryButton('Save', onTap: _save, busy: _saving),
          ),
        ],
      );
}

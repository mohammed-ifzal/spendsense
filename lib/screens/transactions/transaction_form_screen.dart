import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../models/account.dart';
import '../../models/parsed_transaction.dart';
import '../../models/person.dart';
import '../../models/transaction.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';
import 'entry_parts.dart';
import 'split_controller.dart';

/// One entry, before it is saved. Two layouts over the same state:
///
/// * Check and save: a confident parse ([parsed]) as a short list to confirm.
/// * The full form: everything else, and editing [existing].
///
/// Nothing is saved until Save is pressed. Pops with the saved [Transaction].
class TransactionFormScreen extends StatefulWidget {
  final List<Account> accounts;
  final Transaction? existing;

  /// Claude's parse of a natural-language entry, or a bill being logged.
  final ParsedTransaction? parsed;

  /// The original text, stored in `merchant_raw`.
  final String? rawText;

  const TransactionFormScreen({
    super.key,
    required this.accounts,
    this.existing,
    this.parsed,
    this.rawText,
  });

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late final _split = SplitController(_amount);

  late String _accountId;
  late TxDirection _direction;
  late DateTime _occurredAt;
  String? _category;
  late bool _splitOn;
  late bool _review;
  bool _saving = false;
  bool _saved = false;
  String? _error;

  /// Fixed for the life of this form, so pressing Save again after a failure
  /// updates the same row instead of adding a second one.
  late final String _txId =
      widget.existing?.id ?? SupabaseService.instance.newId();

  /// An existing entry's people must be known before it can be saved or
  /// split; otherwise a split could be rewritten blind.
  late bool _linksLoaded = widget.existing == null;
  bool _linksFailed = false;

  /// Tied to what a person owes, so the amount and direction are fixed.
  bool _isRepayment = false;

  /// Someone already settled their share, so the bill and shares are fixed.
  bool _hasSettledShare = false;

  List<Person> _known = [];

  bool get _isEditing => widget.existing != null;
  bool get _moneyLocked => _isRepayment || _hasSettledShare;

  /// Marked as a split without anyone attached: only my own share is kept.
  bool get _splitWithoutPeople =>
      _splitOn && !_split.hasPeople && _split.mySharePaise != null;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final p = widget.parsed;
    final amount = ex?.amount ?? p?.amount;
    if (amount != null) _amount.text = moneyInput(paiseFromDouble(amount));
    _note.text = ex?.note ?? p?.note ?? '';
    _category = ex?.category ?? p?.category;
    _accountId =
        ex?.accountId ??
        _accountNamed(p?.accountName) ??
        (widget.accounts.spending ?? widget.accounts.first).id;
    _direction = ex?.direction ?? p?.direction ?? TxDirection.debit;
    _occurredAt =
        ex?.occurredAt ?? _withNowTime(p?.occurredOn) ?? DateTime.now();
    _splitOn =
        _direction == TxDirection.debit && (ex?.isSplit ?? p?.isSplit ?? false);
    final own = ex?.ownShare ?? p?.ownShare;
    if (own != null) _split.load(ownSharePaise: paiseFromDouble(own));
    _review = p != null && !p.isLowConfidence && p.amount != null;
    _split.addListener(_changed);
    _loadPeople();
  }

  @override
  void dispose() {
    _split.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() => _error = null);
  }

  String? _accountNamed(String? name) =>
      widget.accounts.where((a) => a.name == name).firstOrNull?.id;

  /// Parsed dates are date-only; keep the current time of day.
  DateTime? _withNowTime(DateTime? date) {
    if (date == null) return null;
    final now = DateTime.now();
    return DateTime(date.year, date.month, date.day, now.hour, now.minute);
  }

  Future<void> _loadPeople() async {
    var known = <Person>[];
    try {
      known = await SupabaseService.instance.getPeople();
    } catch (_) {
      // Only name suggestions: the form works without them.
    }
    var links = <TransactionPersonLink>[];
    if (widget.existing != null) {
      try {
        links = await SupabaseService.instance.getTransactionPeople(
          widget.existing!.id,
        );
      } catch (_) {
        if (mounted) setState(() => _linksFailed = true);
        return;
      }
    }
    if (!mounted) return;
    // Receivables only: a repayment is its own entry, and payables are
    // standalone.
    final shares = links
        .where(
          (l) =>
              l.kind == SettleKind.share &&
              l.direction == SettleDirection.owesMe,
        )
        .toList();
    if (shares.isNotEmpty) _split.load(links: shares);
    setState(() {
      _known = known;
      _linksLoaded = true;
      _linksFailed = false;
      _isRepayment = links.any((l) => l.kind == SettleKind.repayment);
      _hasSettledShare = shares.any((l) => l.settled);
      if (shares.isNotEmpty) _splitOn = true;
    });
  }

  // ── Changes ──────────────────────────────────────────────────────

  void _setDirection(TxDirection direction) {
    if (direction == TxDirection.credit && _splitOn) {
      showMessage(
        'A split bill must be money out. Turn the split off first.',
        isError: true,
      );
      return;
    }
    setState(() => _direction = direction);
  }

  void _toggleSplit(bool on) {
    setState(() => _splitOn = on);
    if (!on) {
      _split.clear();
    } else if (!_split.hasPeople) {
      _openPeople();
    }
  }

  void _togglePerson(String name) => _split.contains(name)
      ? _split.removePerson(name)
      : _split.addPerson(name);

  /// Everyone known, then new names. The order never changes with the picks,
  /// so chips stay under the finger.
  List<String> get _names => [
    for (final p in _known) p.name,
    for (final p in _split.people)
      if (!_known.any((k) => k.name.toLowerCase() == p.name.toLowerCase()))
        p.name,
  ];

  Future<void> _openPeople() => showAppSheet<void>(
    context,
    title: 'Who shared it?',
    builder: (_) => PeopleSheet(
      known: _names,
      isPicked: _split.contains,
      onToggle: _togglePerson,
    ),
  );

  Future<void> _pickDate() async {
    final picked = await pickDate(context, initial: _occurredAt);
    if (picked == null || !mounted) return;
    // Keep the time of day; only the date changes.
    setState(
      () => _occurredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurredAt.hour,
        _occurredAt.minute,
      ),
    );
  }

  Future<void> _pickCategory() async {
    final picked = await pickCategory(context, selected: _category);
    if (picked == null || !mounted) return;
    setState(() => _category = picked.isEmpty ? null : picked);
  }

  // ── Saving ───────────────────────────────────────────────────────

  /// Why this can't be saved, in words; null when it can.
  String? _problem() {
    final amount = _split.amountPaise;
    if (amount == null) return 'Enter a valid amount, with at most 2 decimals.';
    if (amount <= 0) return 'The amount must be more than ₹0.00.';
    if (!_splitOn) return null;
    if (_split.hasPeople) {
      if (_direction != TxDirection.debit) {
        return 'A split bill must be money out.';
      }
      if (_split.allocatedPaise == null) {
        return 'Every share needs a valid amount.';
      }
      // The hard rule: exact to the paisa, never a warning.
      if (!_split.reconciled) return 'The shares must add up to the amount.';
      final empty = _split.people.where((p) => p.paise == 0).firstOrNull;
      if (empty != null) {
        return '${empty.name} has no share. Give them one or take them out.';
      }
      return null;
    }
    final own = _split.mySharePaise;
    if (own == null && _split.myShare.text.trim().isEmpty) {
      return 'Add who shared it, or turn the split off.';
    }
    if (own == null || own < 0 || own > amount) {
      return 'Your share must be between ₹0.00 and the amount.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    final problem = _problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });

    final amount = rupeesFromPaise(_split.amountPaise!);
    final category = (_category ?? '').trim().toLowerCase();
    final note = _note.text.trim();
    final isSplit = _splitOn && (_split.hasPeople || _splitWithoutPeople);
    final own = isSplit ? _split.mySharePaise : null;
    final ownShare = own == null ? null : rupeesFromPaise(own);
    final splitCount = !isSplit
        ? null
        : _split.hasPeople
        ? _split.people.length + 1
        : (widget.existing?.splitCount ?? widget.parsed?.splitCount);
    final people = _split.changes;
    final svc = SupabaseService.instance;

    try {
      Transaction? saved;
      final ex = widget.existing;
      if (ex != null) {
        saved = Transaction(
          id: _txId,
          userId: ex.userId,
          accountId: _accountId,
          amount: amount,
          direction: _direction,
          category: category.isEmpty ? null : category,
          note: note.isEmpty ? null : note,
          merchantRaw: ex.merchantRaw,
          source: ex.source,
          isSplit: isSplit,
          ownShare: ownShare,
          splitTotal: isSplit ? amount : null,
          splitCount: splitCount,
          occurredAt: _occurredAt,
        );
        await svc.saveTransaction(saved, people: people);
      } else {
        saved = await svc.createTransaction(
          id: _txId,
          people: people,
          accountId: _accountId,
          amount: amount,
          direction: _direction,
          category: category.isEmpty ? null : category,
          note: note.isEmpty ? null : note,
          merchantRaw: widget.rawText,
          isSplit: isSplit,
          ownShare: ownShare,
          splitTotal: isSplit ? amount : null,
          splitCount: splitCount,
          occurredAt: _occurredAt,
        );
      }
      notifyTransactionsChanged();
      if (!mounted) return;
      setState(() => _saved = true);
      await savedPause();
      // Popped with the entry: a logged bill links to it.
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Couldn’t save: ${friendlyError(e)}';
        });
      }
    }
  }

  // ── Layout ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final canSave =
        _linksLoaded && (!_splitOn || !_split.hasPeople || _split.reconciled);
    return AppPage(
      title: _review
          ? 'Check and save'
          : _isEditing
          ? 'Edit entry'
          : 'New entry',
      lead: PageLead.close,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error != null) ...[
            InlineNote(_error!),
            const SizedBox(height: 12),
          ],
          PrimaryButton(
            'Save',
            busy: _saving && !_saved,
            done: _saved,
            onTap: canSave ? _save : null,
          ),
        ],
      ),
      children: _review ? _reviewBody() : _formBody(),
    );
  }

  Widget _amountField({bool autofocus = false}) => HeroAmountField(
    controller: _amount,
    autofocus: autofocus,
    readOnly: _moneyLocked,
    // The untouched shares follow the new total live.
    onChanged: (_) => _split.allocate(),
  );

  // ── Check and save ───────────────────────────────────────────────

  List<Widget> _reviewBody() {
    final account = widget.accounts
        .firstWhere((a) => a.id == _accountId)
        .displayName;
    return [
      if (widget.rawText != null) ...[
        Text('You wrote: ${widget.rawText}', style: AppText.support),
        const SizedBox(height: 4),
      ],
      _amountField(),
      const SizedBox(height: 4),
      AppCard(
        children: [
          KeyValueRow(
            'Type',
            _direction == TxDirection.debit ? 'Money out' : 'Money in',
            onTap: () async {
              final picked = await pickOption(
                context,
                title: 'Type',
                selected: _direction,
                options: const {
                  TxDirection.debit: 'Money out',
                  TxDirection.credit: 'Money in',
                },
              );
              if (picked != null && mounted) _setDirection(picked);
            },
          ),
          KeyValueRow(
            'What',
            _note.text.trim().isEmpty ? 'Add a note' : _note.text.trim(),
            onTap: () async {
              final text = await askText(
                context,
                title: 'What was it?',
                label: 'Note',
                initial: _note.text,
                allowEmpty: true,
              );
              if (text != null && mounted) setState(() => _note.text = text);
            },
          ),
          KeyValueRow(
            'Category',
            categoryStyle(_category).label,
            onTap: _pickCategory,
          ),
          KeyValueRow(
            'Account',
            account,
            onTap: () async {
              final picked = await pickOption(
                context,
                title: 'Account',
                selected: _accountId,
                options: {for (final a in widget.accounts) a.id: a.displayName},
              );
              if (picked != null && mounted) {
                setState(() => _accountId = picked);
              }
            },
          ),
          KeyValueRow('Date', dayShort(_occurredAt), onTap: _pickDate),
        ],
      ),
      if (_splitOn) _whoSharedIt(),
    ];
  }

  Widget _whoSharedIt() {
    final expected = (widget.parsed?.splitCount ?? 0) - 1;
    final picked = _split.people.length;
    final shares = _split.people.map((p) => p.paise).toSet();
    final others = _split.receivablesPaise;
    void editShares() => setState(() => _review = false);
    return Section(
      title: 'Who shared it?',
      top: 24,
      hint: expected > 0 ? '$picked of $expected picked' : '$picked picked',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChipWrap(
            children: [
              for (final n in _names)
                AppChip(
                  n,
                  selected: _split.contains(n),
                  onTap: () => _togglePerson(n),
                ),
              AppChip(
                'New',
                icon: Icons.add_rounded,
                onTap: () async {
                  final name = await askText(
                    context,
                    title: 'Who shared it?',
                    label: 'Name',
                    action: 'Add',
                    capitalization: TextCapitalization.words,
                  );
                  if (name != null) _split.addPerson(name);
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          AppCard(
            children: [
              KeyValueRow(
                'Your share',
                money(_split.mySharePaise ?? _split.amountPaise ?? 0),
                onTap: editShares,
              ),
              if (picked > 0)
                KeyValueRow(
                  picked == 1
                      ? '${_split.people.first.name} owes you'
                      : shares.length == 1
                      ? 'Each of them owes you'
                      : 'They owe you in all',
                  money(shares.length == 1 ? shares.first ?? 0 : others ?? 0),
                  onTap: editShares,
                ),
              if (picked > 0 && !_split.reconciled) _Adds(_split),
            ],
          ),
        ],
      ),
    );
  }

  // ── The full form ────────────────────────────────────────────────

  List<Widget> _formBody() {
    final out = _direction == TxDirection.debit;
    return [
      SegmentedToggle<TxDirection>(
        options: const {
          TxDirection.debit: 'Money out',
          TxDirection.credit: 'Money in',
        },
        selected: _direction,
        onChanged: _moneyLocked ? null : _setDirection,
      ),
      if (_moneyLocked || _linksFailed) ...[
        const SizedBox(height: 12),
        Text(
          _linksFailed
              ? 'Couldn’t load who shares this bill.'
              : _isRepayment
              ? 'This is a repayment. To change the amount, delete it and '
                    'record it again.'
              : 'A share of this bill is already settled, so the amount '
                    'and shares are fixed.',
          style: AppText.support,
        ),
        if (_linksFailed)
          TextLink(
            'Try again',
            onTap: () {
              setState(() => _linksFailed = false);
              _loadPeople();
            },
          ),
      ],
      const SizedBox(height: 12),
      Text(
        out ? 'Amount that left your account' : 'Amount that came in',
        style: AppText.small,
      ),
      _amountField(autofocus: !_isEditing && _amount.text.isEmpty),
      const SizedBox(height: 4),
      Field(
        'Account',
        child: ChipWrap(
          children: [
            for (final a in widget.accounts)
              AppChip(
                a.displayName,
                selected: a.id == _accountId,
                onTap: () => setState(() => _accountId = a.id),
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Field('Category', child: _categoryChips(out)),
      const SizedBox(height: 20),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: AppTextField(
              label: 'Note',
              controller: _note,
              capitalization: TextCapitalization.sentences,
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 132,
            child: Field(
              'Date',
              child: PickerBox(
                dayShort(_occurredAt),
                icon: Icons.calendar_today_outlined,
                onTap: _pickDate,
              ),
            ),
          ),
        ],
      ),
      if (out && !_isRepayment) ...[
        const SizedBox(height: 20),
        AppCard(
          children: [
            SwitchRow(
              title: 'Split this bill',
              subtitle: 'You paid, others owe you a share',
              value: _splitOn,
              onChanged: _linksLoaded && !_moneyLocked ? _toggleSplit : null,
            ),
          ],
        ),
        if (_splitOn) ...[
          const SizedBox(height: 20),
          _shares(),
          if (!_moneyLocked) ...[
            const SizedBox(height: 12),
            ButtonPair(
              OutlineButton(
                'Add person',
                onTap: _linksLoaded ? _openPeople : null,
              ),
              OutlineButton(
                'Split evenly',
                onTap: _split.hasPeople && (_split.amountPaise ?? 0) > 0
                    ? _split.splitEvenly
                    : null,
              ),
            ),
          ],
        ],
      ],
    ];
  }

  Widget _categoryChips(bool out) {
    final usual = out
        ? const ['food', 'transport', 'shopping', 'bills', 'subscriptions']
        : const ['income', 'transfer', 'other'];
    final current = _category?.trim().toLowerCase() ?? '';
    return ChipWrap(
      children: [
        for (final c in [
          ...usual,
          if (current.isNotEmpty && !usual.contains(current)) current,
        ])
          AppChip(
            categoryStyle(c).label,
            icon: categoryStyle(c).icon,
            selected: c == current,
            // Tapping the chosen one again clears it.
            onTap: () => setState(() => _category = c == current ? null : c),
          ),
        AppChip('More', onTap: _pickCategory),
      ],
    );
  }

  Widget _shares() => AppCard(
    children: [
      _ShareRow(
        name: 'You',
        controller: _split.myShare,
        touched: _split.myShareTouched,
        locked: _moneyLocked,
        onEdited: () => _split.edited(null),
        onRelease: _split.hasPeople ? () => _split.release(null) : null,
      ),
      for (final p in _split.people)
        _ShareRow(
          key: ObjectKey(p),
          name: p.name,
          controller: p.controller,
          touched: p.touched,
          locked: _moneyLocked,
          onEdited: () => _split.edited(p),
          onRelease: () => _split.release(p),
        ),
      if (_split.hasPeople) _Adds(_split),
    ],
  );
}

/// Who, whether the share adjusts by itself, and the share.
class _ShareRow extends StatelessWidget {
  final String name;
  final TextEditingController controller;
  final bool touched;
  final bool locked;
  final VoidCallback onEdited;
  final VoidCallback? onRelease;

  const _ShareRow({
    super.key,
    required this.name,
    required this.controller,
    required this.touched,
    required this.locked,
    required this.onEdited,
    required this.onRelease,
  });

  @override
  Widget build(BuildContext context) {
    final canRelease = touched && !locked && onRelease != null;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 68),
      child: Row(
        children: [
          PersonTile(name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong,
                ),
                if (!locked)
                  Text(
                    touched ? 'Set by you' : 'Adjusts by itself',
                    style: touched
                        ? AppText.small.copyWith(color: AppColors.accent)
                        : AppText.small,
                  ),
              ],
            ),
          ),
          if (canRelease)
            AppIconButton(
              Icons.restart_alt_rounded,
              label: 'Let $name’s share adjust by itself again',
              size: 22,
              color: AppColors.accent,
              onTap: onRelease,
            ),
          SizedBox(
            width: canRelease ? 108 : 116,
            child: _ShareBox(
              controller: controller,
              highlighted: touched && !locked,
              label: '$name, share',
              readOnly: locked,
              onChanged: (_) => onEdited(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShareBox extends StatefulWidget {
  final TextEditingController controller;
  final bool highlighted;
  final bool readOnly;
  final String label;
  final ValueChanged<String> onChanged;

  const _ShareBox({
    required this.controller,
    required this.highlighted,
    required this.readOnly,
    required this.label,
    required this.onChanged,
  });

  @override
  State<_ShareBox> createState() => _ShareBoxState();
}

class _ShareBoxState extends State<_ShareBox> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// The field is only as wide as its digits; the whole box should open it.
  void _edit() {
    _focus.requestFocus();
    widget.controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.controller.text.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
      borderSide: BorderSide(
        color: widget.highlighted ? AppColors.accent : AppColors.line,
      ),
    );
    // The ₹ sits against the number, which a right-aligned prefix can't do.
    return Semantics(
      label: widget.label,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.readOnly ? null : _edit,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: ShapeDecoration(color: AppColors.card1, shape: border),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Text(kRupeeSymbol, style: AppText.bodyStrong),
                Flexible(
                  child: IntrinsicWidth(
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      readOnly: widget.readOnly,
                      onChanged: widget.onChanged,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textAlign: TextAlign.right,
                      style: AppText.bodyStrong,
                      decoration: const InputDecoration(
                        isCollapsed: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        constraints: BoxConstraints(minWidth: 24),
                        contentPadding: EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "All ₹500.00 shared out", or how far off it is.
class _Adds extends StatelessWidget {
  final SplitController split;
  const _Adds(this.split);

  @override
  Widget build(BuildContext context) {
    final total = split.amountPaise ?? 0;
    final gap = split.gapPaise;
    final ok = gap == 0;
    final text = total <= 0
        ? 'Enter the amount first'
        : gap == null
        ? 'Every share needs a valid amount'
        : ok
        ? 'All ${money(total)} shared out'
        : gap > 0
        ? '${money(gap)} still to share'
        : '${money(-gap)} too much';
    final color = ok ? AppColors.income : AppColors.text;
    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Icon(
              ok
                  ? Icons.check_circle_outline_rounded
                  : Icons.error_outline_rounded,
              size: 20,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: AppText.support.copyWith(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

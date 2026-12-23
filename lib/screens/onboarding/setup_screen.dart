import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../core/format.dart';
import '../../models/account.dart';
import '../../services/app_lock_service.dart';
import '../../services/setup_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'setup_parts.dart';

const _channel = MethodChannel('finance_tracker/quick_entry');

/// First run: account names and balances, monthly limits, the quick settings
/// tile and app lock. Each step saves when Next is tapped.
class SetupScreen extends StatefulWidget {
  /// Called when the last step is finished or skipped.
  final VoidCallback onDone;

  const SetupScreen({super.key, required this.onDone});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  /// The tile and app lock only exist in the Android app.
  static const _steps = kIsWeb ? 2 : 4;

  int _step = 0;
  bool _busy = false;
  String? _error;

  List<Account>? _accounts;
  bool _loadFailed = false;
  final _drafts = <String, AccountDraft>{};

  /// What 'addTile' answered; null before it is tapped.
  String? _tile;
  String? _lockNote;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final d in _drafts.values) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    try {
      const limit = Duration(seconds: 20);
      // Sign-in creates the accounts, and may still be doing so.
      await SupabaseService.instance.ensureDefaultAccounts().timeout(limit);
      final accounts =
          await SupabaseService.instance.getAccounts().timeout(limit);
      if (accounts.isEmpty) throw StateError('no accounts');
      if (!mounted) return;
      for (final a in accounts) {
        _drafts.putIfAbsent(a.id, () => AccountDraft(a));
      }
      setState(() => _accounts = accounts);
    } catch (e) {
      debugPrint('[SetupScreen] load error: $e');
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _goTo(int step) => setState(() {
        _step = step;
        _error = null;
      });

  Future<void> _advance() async {
    if (_step < _steps - 1) {
      _goTo(_step + 1);
    } else {
      setState(() => _busy = true);
      await SetupService.markDone();
      if (mounted) widget.onDone();
    }
  }

  Future<void> _next() async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final updates = switch (_step) {
      0 => _accountUpdates(),
      1 => _limitUpdates(),
      _ => const <String, Map<String, dynamic>>{},
    };
    if (updates == null) return;
    if (updates.isNotEmpty) {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        for (final e in updates.entries) {
          await SupabaseService.instance
              .updateAccount(e.key, e.value)
              .timeout(const Duration(seconds: 20));
        }
        notifyTransactionsChanged();
      } catch (e) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = 'Couldn’t save: ${friendlyError(e)}';
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() => _busy = false);
    }
    await _advance();
  }

  /// Null when a field doesn't read as an amount.
  Map<String, Map<String, dynamic>>? _accountUpdates() {
    final updates = <String, Map<String, dynamic>>{};
    var valid = true;
    setState(() {
      for (final a in _accounts!) {
        final d = _drafts[a.id]!;
        final text = d.balance.text.trim();
        final paise = text.isEmpty ? 0 : paiseFromText(text);
        d.balanceError =
            paise == null ? 'Enter an amount like 1,234.50' : null;
        if (paise == null) {
          valid = false;
          continue;
        }
        final name = d.name.text.trim();
        updates[a.id] = {
          'display_name': name.isEmpty ? a.displayName : name,
          'icon': d.icon,
          'starting_balance': rupeesFromPaise(paise),
        };
      }
    });
    return valid ? updates : null;
  }

  Map<String, Map<String, dynamic>>? _limitUpdates() {
    final updates = <String, Map<String, dynamic>>{};
    var valid = true;
    setState(() {
      for (final a in _accounts!) {
        final d = _drafts[a.id]!;
        final text = d.limit.text.trim();
        final paise = text.isEmpty ? 0 : paiseFromText(text);
        d.limitError = paise == null || paise < 0
            ? 'Enter an amount, or leave it empty'
            : null;
        if (d.limitError != null) {
          valid = false;
          continue;
        }
        updates[a.id] = {
          'monthly_limit': paise == 0 ? null : rupeesFromPaise(paise!),
        };
      }
    });
    return valid ? updates : null;
  }

  Future<void> _pickIcon(AccountDraft draft) async {
    final picked = await pickAccountIcon(context, draft.icon);
    if (picked != null && mounted) setState(() => draft.icon = picked);
  }

  Future<void> _addTile() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? result;
    try {
      result = await _channel.invokeMethod<String>('addTile');
    } catch (e) {
      debugPrint('[SetupScreen] addTile error: $e');
      result = 'manual';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _tile = result;
    });
    if (result == 'manual') await showTileSteps(context);
  }

  Future<void> _setLock(bool on) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _lockNote = null;
    });
    final lock = AppLockService.instance;
    String? note;
    if (on && !await lock.isDeviceSupported()) {
      note = 'Set up a screen lock on your phone first.';
    } else if (await lock.authenticate(reason: 'Confirm it’s you')) {
      await lock.setEnabled(on);
    } else {
      note = 'That didn’t go through. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _lockNote = note;
    });
  }

  @override
  Widget build(BuildContext context) {
    final needsAccounts = _step < 2;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _goTo(_step - 1);
      },
      child: AppPage.bare(
        key: ValueKey(_step),
        footer: PrimaryButton(
          _step == _steps - 1 ? 'Finish' : 'Next',
          busy: _busy && _step != 2,
          onTap: needsAccounts && _accounts == null ? null : _next,
        ),
        children: [
          SetupHeader(
            step: _step + 1,
            steps: _steps,
            onBack: _step == 0 || _busy ? null : () => _goTo(_step - 1),
            onSkip: _busy ? null : _advance,
          ),
          const SizedBox(height: 20),
          ...switch (_step) {
            0 => _accountsStep(),
            1 => _limitsStep(),
            2 => _tileStep(),
            _ => _lockStep(),
          },
          if (_error != null) ...[
            const SizedBox(height: 16),
            InlineNote(_error!),
          ],
        ],
      ),
    );
  }

  List<Widget> _heading(String title, String text) => [
        Semantics(header: true, child: Text(title, style: AppText.title)),
        const SizedBox(height: 12),
        Text(text, style: AppText.body.copyWith(color: AppColors.muted)),
        const SizedBox(height: 20),
      ];

  /// Stands in for the fields until the accounts have loaded.
  Widget _waiting() => _loadFailed
      ? ErrorState(what: 'your accounts', onRetry: _load)
      : const Loading(child: SkeletonCard());

  List<Widget> _accountsStep() => [
        ..._heading('Your three accounts',
            'Rename them if you like, and enter what’s in each one today.'),
        if (_accounts == null)
          _waiting()
        else
          for (final (i, a) in _accounts!.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            AccountSetupCard(
              account: a,
              draft: _drafts[a.id]!,
              onPickIcon: () => _pickIcon(_drafts[a.id]!),
            ),
          ],
      ];

  List<Widget> _limitsStep() => [
        ..._heading('Want a spending warning?',
            'We’ll tell you when an account goes past its limit for the month. It never stops you spending.'),
        if (_accounts == null)
          _waiting()
        else
          for (final (i, a) in _accounts!.indexed) ...[
            if (i > 0) const SizedBox(height: 20),
            MoneyField(
              label: '${_drafts[a.id]!.shownName}, each month',
              controller: _drafts[a.id]!.limit,
              hint: 'No limit',
              error: _drafts[a.id]!.limitError,
              textInputAction: i == _accounts!.length - 1
                  ? TextInputAction.done
                  : TextInputAction.next,
            ),
          ],
      ];

  List<Widget> _tileStep() => [
        ..._heading('Log a payment from anywhere',
            'Add the Log Transaction tile to your phone’s quick settings. Swipe down, tap it, and type what you paid.'),
        const QuickSettingsPicture(),
        const SizedBox(height: 20),
        OutlineButton('Add the tile', busy: _busy, onTap: _addTile),
        const SizedBox(height: 12),
        switch (_tile) {
          'added' =>
            const InlineNote('Added to your quick settings.', ok: true),
          'already' => const InlineNote(
              'The tile is already in your quick settings.',
              ok: true),
          'dismissed' => const Text(
              'Not added. You can try again, or add it later by editing your quick settings.',
              style: AppText.small),
          _ => const Text(
              'Android asks you to confirm. You can also add it later by editing your quick settings.',
              style: AppText.small),
        },
      ];

  List<Widget> _lockStep() => [
        ..._heading('Lock SpendSense?',
            'Ask for your fingerprint or phone PIN when the app opens. The tile is locked too.'),
        ValueListenableBuilder<bool>(
          valueListenable: AppLockService.instance.enabled,
          builder: (context, on, _) => AppCard(children: [
            SwitchRow(
              title: 'App lock',
              subtitle: 'Turns on after you confirm it’s you',
              value: on,
              onChanged: _setLock,
            ),
          ]),
        ),
        if (_lockNote != null) ...[
          const SizedBox(height: 8),
          InlineNote(_lockNote!),
        ],
        const SizedBox(height: 12),
        const Text(
            'With the lock on, the home-screen widget hides your amounts. You can change both later in Settings.',
            style: AppText.small),
      ];
}

/// What is typed for one account, kept across steps.
class AccountDraft {
  final TextEditingController name;
  final TextEditingController balance;
  final TextEditingController limit;
  final String originalName;
  String icon;
  String? balanceError;
  String? limitError;

  AccountDraft(Account a)
      : name = TextEditingController(text: a.displayName),
        balance = TextEditingController(
            text: a.startingBalance == 0
                ? ''
                : moneyInput(paiseFromDouble(a.startingBalance))),
        limit = TextEditingController(
            text: a.monthlyLimit == null
                ? ''
                : moneyInput(paiseFromDouble(a.monthlyLimit!))),
        originalName = a.displayName,
        icon = a.icon ?? kDefaultAccountIcon[a.name] ?? 'wallet';

  String get shownName =>
      name.text.trim().isEmpty ? originalName : name.text.trim();

  void dispose() {
    name.dispose();
    balance.dispose();
    limit.dispose();
  }
}

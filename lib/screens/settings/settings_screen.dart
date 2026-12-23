import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../demo/demo_mode.dart';
import '../../models/account.dart';
import '../../services/app_lock_service.dart';
import '../../services/notification_service.dart';
import '../../services/supabase_service.dart';
import '../../services/widget_service.dart';
import '../../widgets/widgets.dart';
import 'account_edit_screen.dart';
import 'delete_account_screen.dart';
import 'export_sheet.dart';
import 'privacy_screen.dart';
import 'widgets_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<Account>? _accounts;
  bool _failed = false;
  int _load = 0;

  @override
  void initState() {
    super.initState();
    transactionsChanged.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    transactionsChanged.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final load = ++_load;
    if (_failed) setState(() => _failed = false);
    try {
      final accounts = await SupabaseService.instance
          .getAccounts()
          .timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(() => _accounts = accounts);
    } catch (_) {
      if (!mounted || load != _load) return;
      if (_accounts == null) {
        setState(() => _failed = true);
      } else {
        showMessage('Couldn’t refresh. Check your connection.', isError: true);
      }
    }
  }

  /// Both directions ask for the fingerprint or PIN first, so someone
  /// holding an unlocked phone can't flip it.
  Future<void> _setAppLock(bool value) async {
    final lock = AppLockService.instance;
    if (!await lock.isDeviceSupported()) {
      showMessage(
          'Add a fingerprint or PIN in your phone’s settings first.',
          isError: true);
      return;
    }
    final ok = await lock.authenticate(
        reason: value ? 'Turn on app lock' : 'Turn off app lock');
    if (ok) await lock.setEnabled(value);
  }

  void _leaveDemo() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    Demo.stop();
  }

  Future<void> _signOut() async {
    final sure = await confirmSheet(
      context,
      title: 'Sign out?',
      message: 'You’ll need your email and password to sign in again.',
      action: 'Sign out',
    );
    if (!sure || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await SupabaseService.instance.signOut();
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      showMessage('Couldn’t sign out: ${friendlyError(e)}', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = Demo.active.value;
    final email = supabase.auth.currentUser?.email;
    // Reminders, app lock and the widget belong to the Android app, and to a
    // real account.
    final onPhone = !kIsWeb && !demo;
    final reminders = NotificationService.instance;
    return AppPage(
      title: 'Settings',
      onRefresh: _reload,
      children: [
        Section(title: 'Accounts', top: 8, child: _accountsCard()),
        if (onPhone) Section(
          title: 'Reminders',
          child: AppCard(children: [
            _Toggle(
              title: 'Bills',
              subtitle: '9 am the day before, and on the day',
              value: reminders.billsOn,
              onChanged: reminders.setBills,
            ),
            _Toggle(
              title: 'Budgets',
              subtitle: 'When you reach 90% of a budget',
              value: reminders.budgetsOn,
              onChanged: reminders.setBudgets,
            ),
          ]),
        ),
        if (onPhone) Section(
          title: 'Home screen',
          child: AppCard(children: [
            ListRow(
              leading: const IconTile(Icons.widgets_outlined),
              title: 'Widgets',
              subtitle: '${HomeWidgetKind.values.length} to choose from',
              chevron: true,
              onTap: () => openPage(context, const WidgetsScreen()),
            ),
          ]),
        ),
        if (onPhone) Section(
          title: 'Privacy',
          child: AppCard(children: [
            _Toggle(
              title: 'App lock',
              subtitle: 'Fingerprint or phone PIN to open',
              value: AppLockService.instance.enabled,
              onChanged: _setAppLock,
            ),
            _Toggle(
              title: 'Hide amounts on widgets',
              subtitle: 'Shows dots instead of numbers',
              value: WidgetService.instance.hideAmounts,
              onChanged: WidgetService.instance.setHideAmounts,
            ),
          ]),
        ),
        Section(
          title: 'Your data',
          child: AppCard(children: [
            ListRow(
              leading: const IconTile(Icons.file_download_outlined),
              title: 'Export entries',
              subtitle: 'A CSV file you can open in Excel',
              chevron: true,
              onTap: () => showExportSheet(context),
            ),
            ListRow(
              leading: const IconTile(Icons.shield_outlined),
              title: 'Privacy note',
              subtitle: 'What’s stored, who can see it, how to delete it',
              chevron: true,
              onTap: () => openPage(context, const PrivacyScreen()),
            ),
          ]),
        ),
        if (demo)
          Section(
            title: 'Demo',
            child: AppCard(children: [
              const ListRow(
                leading: IconTile(Icons.person_outline_rounded),
                title: 'You’re in the demo',
                subtitle: 'Made-up data. Changes are gone when you leave',
              ),
              ActionRow(kIsWeb ? 'Sign in' : 'Leave the demo',
                  onTap: _leaveDemo),
            ]),
          )
        else Section(
          title: 'Login',
          child: AppCard(children: [
            ListRow(
              leading: const IconTile(Icons.person_outline_rounded),
              title: email ?? 'Your account',
              subtitle: 'Signed in',
            ),
            ActionRow('Sign out', onTap: _signOut),
            ActionRow('Delete account and data',
                onTap: () => openPage(context, const DeleteAccountScreen())),
          ]),
        ),
      ],
    );
  }

  Widget _accountsCard() {
    final accounts = _accounts;
    if (accounts == null) {
      if (!_failed) return const Loading(child: SkeletonCard(rows: 3));
      return AppCard(children: [
        ListRow(
          leading: const IconTile(Icons.cloud_off_outlined),
          title: 'Couldn’t load your accounts',
          subtitle: 'Tap to try again',
          onTap: _reload,
        ),
      ]);
    }
    return AppCard(children: [
      for (final a in accounts)
        AccountRow(
          a,
          subtitle: a.monthlyLimit == null
              ? 'No monthly limit'
              : 'Warns above ${money(paiseFromDouble(a.monthlyLimit!))} a month',
          onTap: () => openPage(context, AccountEditScreen(account: a)),
        ),
    ]);
  }
}

class _Toggle extends StatelessWidget {
  final String title;
  final String subtitle;
  final ValueNotifier<bool> value;
  final ValueChanged<bool> onChanged;

  const _Toggle({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: value,
        builder: (context, on, _) => SwitchRow(
          title: title,
          subtitle: subtitle,
          value: on,
          onChanged: onChanged,
        ),
      );
}

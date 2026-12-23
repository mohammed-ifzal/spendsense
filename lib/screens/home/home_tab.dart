import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../core/spending.dart';
import '../../demo/demo_mode.dart';
import '../../models/account.dart';
import '../../models/recurring_payment.dart';
import '../../models/transaction.dart';
import '../../models/transaction_filter.dart';
import '../../services/quick_entry_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import '../activity/activity_screen.dart';
import '../activity/day_list.dart';
import '../plan/bill_sheets.dart';
import 'safe_to_spend_sheet.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeData {
  final List<Account> accounts;
  final Map<String, int> balances;
  final Map<String, int> monthOut;
  final List<RecurringPayment> bills;
  final List<Transaction> week;
  final List<Transaction> recent;

  const _HomeData({
    required this.accounts,
    required this.balances,
    required this.monthOut,
    required this.bills,
    required this.week,
    required this.recent,
  });
}

class _HomeTabState extends State<HomeTab> with WidgetsBindingObserver {
  _HomeData? _data;
  bool _failed = false;
  int _load = 0;

  @override
  void initState() {
    super.initState();
    transactionsChanged.addListener(_reload);
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    transactionsChanged.removeListener(_reload);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The day may have changed while the app was away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  Future<void> _reload() async {
    final load = ++_load;
    if (_failed) setState(() => _failed = false);
    try {
      final db = SupabaseService.instance;
      final now = DateTime.now();
      final (accounts, balances, out, bills, week, recent) = await (
        db.getAccounts(),
        db.getAccountBalances(),
        db.getMonthlyDebitTotals(),
        db.getRecurringPayments(),
        db.getTransactionsBetween(
          DateTime(now.year, now.month, now.day - 6),
          DateTime(now.year, now.month, now.day + 1),
        ),
        db.getTransactions(limit: 5),
      ).wait.timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(
        () => _data = _HomeData(
          accounts: [...accounts]
            ..sort(
              (a, b) =>
                  accountSortIndex(a.name).compareTo(accountSortIndex(b.name)),
            ),
          balances: balances.map((k, v) => MapEntry(k, paiseFromDouble(v))),
          monthOut: out.map((k, v) => MapEntry(k, paiseFromDouble(v))),
          bills: bills,
          week: week,
          recent: recent,
        ),
      );
    } catch (e) {
      if (!mounted || load != _load) return;
      if (_data == null) {
        setState(() => _failed = true);
      } else {
        final cause = e is ParallelWaitError
            ? 'no connection.'
            : friendlyError(e);
        showMessage('Couldn’t refresh: $cause', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return AppPage.tab(
      title: 'Home',
      onRefresh: _reload,
      children: data != null
          ? [if (Demo.active.value) const _DemoNote(), ..._content(data)]
          : _failed
          ? [ErrorState(what: 'your balances', onRetry: _reload)]
          : const [_HomeSkeleton()],
    );
  }

  List<Widget> _content(_HomeData data) {
    final now = DateTime.now();
    final spending = data.accounts.spending;
    final safe = SafeToSpend.of(
      accountBalancePaise: data.balances[spending?.id] ?? 0,
      accountId: spending?.id ?? '',
      accountName: spending?.displayName ?? 'Spending',
      payments: data.bills,
      now: now,
    );
    final due =
        data.bills.where((b) => daysBetween(now, b.nextDue) < 7).toList()
          ..sort((a, b) => a.nextDue.compareTo(b.nextDue));

    final dueSoon = due.isEmpty ? null : _dueSoon(due);
    final accounts = _accounts(data);
    final hero = _hero(safe, hasBills: data.bills.isNotEmpty);

    if (data.recent.isEmpty) {
      return [
        hero,
        const Section(title: 'Recent activity', child: _NothingLogged()),
        ?dueSoon,
        accounts,
      ];
    }
    return [
      hero,
      Section(
        title: 'Last 7 days',
        child: WeekBars(lastSevenDays(data.week, now)),
      ),
      ?dueSoon,
      accounts,
      Section(
        title: 'Recent activity',
        link: 'See all',
        onLink: () => openPage(context, const ActivityScreen()),
        child: DayList(data.recent, accounts: data.accounts),
      ),
    ];
  }

  Widget _hero(SafeToSpend safe, {required bool hasBills}) {
    final days = safe.daysLeft == 1 ? '1 day' : '${safe.daysLeft} days';
    final name = safe.accountName;
    final support = safe.balancePaise < 0
        ? '$name is below zero, so there’s nothing to spend from it.'
        : safe.isShort
        ? 'Bills are more than $name has.'
        : hasBills
        ? 'Your $name balance after this month’s bills, shared over the $days left.'
        : 'Your $name balance shared over the $days left. Add your bills to make this exact.';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: HeroBlock(
        label: 'Safe to spend today',
        paise: safe.perDayPaise,
        support: support,
        child: hasBills
            ? TextLink(
                'See how it’s worked out',
                chevron: true,
                onTap: () => showSafeToSpendSheet(context, safe),
              )
            : TextLink(
                'Add a bill',
                chevron: true,
                onTap: () => showBillSheet(context),
              ),
      ),
    );
  }

  Widget _dueSoon(List<RecurringPayment> due) {
    void openPlan() => currentTab.value = AppTab.plan;
    return Section(
      title: 'Due soon',
      link: 'All bills',
      onLink: openPlan,
      child: AppCard(
        children: [
          for (final bill in due)
            ListRow(
              leading: CategoryTile(bill.category ?? 'bills'),
              title: bill.name,
              subtitle: dueText(bill.nextDue),
              amount: money(paiseFromDouble(bill.amount)),
              chevron: true,
              onTap: openPlan,
            ),
        ],
      ),
    );
  }

  Widget _accounts(_HomeData data) {
    var total = 0;
    final rows = <Widget>[];
    for (final account in data.accounts) {
      final balance = data.balances[account.id] ?? 0;
      total += balance;
      void open() => openPage(
        context,
        ActivityScreen(initialFilter: TransactionFilter(accountId: account.id)),
      );
      final limit = account.monthlyLimit == null
          ? null
          : paiseFromDouble(account.monthlyLimit!);
      final out = data.monthOut[account.id] ?? 0;
      rows.add(
        limit != null && out > limit
            ? _OverLimitRow(
                account,
                balancePaise: balance,
                overPaise: out - limit,
                limitPaise: limit,
                onTap: open,
              )
            : AccountRow(account, balancePaise: balance, onTap: open),
      );
    }
    return Section(
      title: 'Accounts',
      child: AppCard(children: [...rows, _TotalRow(total)]),
    );
  }
}

/// An [AccountRow] whose second line says it is over its monthly limit.
class _OverLimitRow extends StatelessWidget {
  final Account account;
  final int balancePaise;
  final int overPaise;
  final int limitPaise;
  final VoidCallback onTap;

  const _OverLimitRow(
    this.account, {
    required this.balancePaise,
    required this.overPaise,
    required this.limitPaise,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(accountIconFor(account.icon, account.name)),
            const SizedBox(width: 12),
            // The warning gets the full width, under the name and balance.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          account.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(money(balancePaise), style: AppText.bodyStrong),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.error_outline_rounded,
                          size: 14,
                          color: AppColors.over,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${money(overPaise)} over its ${money(limitPaise)} limit',
                          style: AppText.small.copyWith(color: AppColors.over),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const RowChevron(),
          ],
        ),
      ),
    ),
  );
}

class _TotalRow extends StatelessWidget {
  final int paise;
  const _TotalRow(this.paise);

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Total',
              style: AppText.body.copyWith(color: AppColors.muted),
            ),
          ),
          Text(
            money(paise),
            style: AppText.bodyStrong.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    ),
  );
}

class _NothingLogged extends StatelessWidget {
  const _NothingLogged();

  @override
  Widget build(BuildContext context) => AppCard.box(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Nothing logged yet', style: AppText.bodyStrong),
        SizedBox(height: 4),
        Text(
          'Tap Add and write what you paid, like “chai 20” or “auto 80 from Spending”.',
          style: AppText.support,
        ),
        SizedBox(height: 16),
        PrimaryButton(
          'Add your first entry',
          onTap: QuickEntryService.openQuickEntry,
        ),
      ],
    ),
  );
}

/// Says the numbers are made up, and how to get out.
class _DemoNote extends StatelessWidget {
  const _DemoNote();

  @override
  Widget build(BuildContext context) => const Row(
    children: [
      Expanded(
        child: Text(
          'Demo with made-up data. Nothing is saved.',
          style: AppText.small,
        ),
      ),
      // On the web the demo is the front door, so this is the way in.
      TextLink(
        kIsWeb ? 'Sign in' : 'Leave',
        alignEnd: true,
        onTap: Demo.stop,
      ),
    ],
  );
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) => const Loading(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 12),
        SkeletonHero('Safe to spend today'),
        Section(
          title: 'Last 7 days',
          child: SizedBox(
            height: 112,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _SkeletonBar(),
                _SkeletonBar(),
                _SkeletonBar(),
                _SkeletonBar(),
                _SkeletonBar(),
                _SkeletonBar(),
                _SkeletonBar(),
              ],
            ),
          ),
        ),
        Section(title: 'Due soon', child: SkeletonCard(rows: 1)),
        Section(title: 'Accounts', child: SkeletonCard()),
      ],
    ),
  );
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar();

  @override
  Widget build(BuildContext context) => const Expanded(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Skeleton(width: 20, height: 40, radius: 4),
        SizedBox(height: 10),
        Skeleton(width: 26, height: 10),
      ],
    ),
  );
}

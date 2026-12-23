import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/spending.dart';
import '../../models/account.dart';
import '../../models/transaction.dart';
import '../../models/transaction_filter.dart';
import '../../services/quick_entry_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';
import '../activity/activity_screen.dart';
import '../activity/date_label.dart';
import 'month_words.dart';
import 'period_tabs.dart';

class InsightsTab extends StatefulWidget {
  const InsightsTab({super.key});

  @override
  State<InsightsTab> createState() => _InsightsTabState();
}

class _InsightsData {
  /// Every entry from [from] to today.
  final List<Transaction> txs;
  final DateTime from;
  final List<Account> accounts;
  final DateTime month;
  final String? summary;

  const _InsightsData({
    required this.txs,
    required this.from,
    required this.accounts,
    required this.month,
    required this.summary,
  });
}

class _InsightsTabState extends State<InsightsTab> with WidgetsBindingObserver {
  var _period = InsightPeriod.month;
  DateTimeRange? _custom;
  _InsightsData? _data;
  bool _failed = false;
  int _load = 0;

  PeriodRange get _range => PeriodRange.of(_period, DateTime.now(),
      from: _custom?.start, to: _custom?.end);

  /// The earliest day any part of the screen needs.
  DateTime get _needFrom {
    final now = DateTime.now();
    final trend = DateTime(now.year, now.month - 5);
    final previous = _range.previousStart;
    return previous.isBefore(trend) ? previous : trend;
  }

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
      final month = DateTime(now.year, now.month);
      final from = _needFrom;
      final (txs, accounts, summary) = await (
        db.getTransactionsBetween(
            from, DateTime(now.year, now.month, now.day + 1)),
        db.getAccounts(),
        db.getMonthlySummary(month),
      ).wait.timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(() => _data = _InsightsData(
            txs: txs,
            from: from,
            accounts: accounts,
            month: month,
            summary: summary,
          ));
    } catch (e) {
      if (!mounted || load != _load) return;
      if (_data == null) {
        setState(() => _failed = true);
      } else {
        final cause = e is ParallelWaitError ? 'no connection.' : friendlyError(e);
        showMessage('Couldn’t refresh: $cause', isError: true);
      }
    }
  }

  Future<void> _select(InsightPeriod period) async {
    var custom = _custom;
    if (period == InsightPeriod.custom) {
      custom = await pickDateRange(context, initial: _custom);
      if (custom == null || !mounted) return;
    } else if (period == _period) {
      return;
    }
    setState(() {
      _period = period;
      _custom = custom;
      // Older dates than were loaded: show loading rather than short totals.
      if (_data != null && _needFrom.isBefore(_data!.from)) _data = null;
    });
    if (_data == null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return AppPage.tab(
      title: 'Insights',
      onRefresh: _reload,
      children: [
        PeriodTabs(selected: _period, onSelect: _select),
        if (data != null)
          ..._content(data)
        else if (_failed)
          ErrorState(what: 'your spending', onRetry: _reload)
        else
          const _InsightsSkeleton(),
      ],
    );
  }

  List<Widget> _content(_InsightsData data) {
    final range = _range;
    final current =
        data.txs.where((t) => range.contains(t.occurredAt)).toList();
    final total = totalSpent(current);
    final byCategory = spentByCategory(current).entries.toList()
      ..sort((a, b) {
        final byAmount = b.value.compareTo(a.value);
        return byAmount != 0
            ? byAmount
            : categoryOrder(a.key).compareTo(categoryOrder(b.key));
      });

    void open(String key) {
      // Entries with no category can't be asked for by category.
      if (key.isEmpty) return;
      openPage(
          context,
          ActivityScreen(
            initialFilter: TransactionFilter(
              dateFrom: range.start,
              dateTo: range.lastDay,
              categories: {
                for (final t in current)
                  if (t.category?.trim().toLowerCase() == key) t.category!,
              },
            ),
          ));
    }

    final wheel = Padding(
      padding: const EdgeInsets.only(top: 24),
      child: CategoryWheel(
        slices: [for (final e in byCategory) WheelSlice(e.key, e.value)],
        label: _wheelLabel(range),
        totalPaise: total,
        onSlice: open,
      ),
    );
    // Nothing anywhere: the wheel and the invitation are the whole screen.
    final hasHistory = totalSpent(data.txs) > 0;
    final comparison = _comparison(
        range,
        total,
        totalSpent(
            data.txs.where((t) => range.previousContains(t.occurredAt))));

    return [
      wheel,
      if (total == 0)
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: EmptyState(
            title: switch (_period) {
              InsightPeriod.custom => 'No spending in these dates',
              final p => 'No spending yet this ${p.name}',
            },
            message:
                'Once you add an entry, this wheel shows where your money goes.',
            action: 'Add an entry',
            onAction: QuickEntryService.openQuickEntry,
          ),
        )
      else ...[
        if (comparison != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Text(comparison,
                textAlign: TextAlign.center, style: AppText.body),
          ),
        Section(
          title: 'Where it went',
          support: 'Tap a category to see its entries.',
          child: AppCard(
            children: [
              for (final e in byCategory)
                ListRow(
                  leading: CategoryTile(e.key),
                  title: categoryStyle(e.key).label,
                  subtitle: '${(e.value * 100 / total).round()}% of spending',
                  amount: money(e.value),
                  chevron: e.key.isNotEmpty,
                  onTap: e.key.isEmpty ? null : () => open(e.key),
                ),
            ],
          ),
        ),
      ],
      if (hasHistory) ..._thisMonth(data),
    ];
  }

  /// These always show the current month, whatever the period.
  List<Widget> _thisMonth(_InsightsData data) {
    final now = DateTime.now();
    final month = data.month;
    final name = DateFormat('MMMM').format(month);
    final spending = data.accounts.spending;
    final quiet = noSpendDays(data.txs,
        accountId: spending?.id ?? '', month: month, now: now);
    final points = [
      for (var i = 5; i >= 0; i--)
        DateTime(month.year, month.month - i),
    ]
        .map((m) => MonthPoint(
            m,
            totalSpent(data.txs.where((t) =>
                t.occurredAt.year == m.year &&
                t.occurredAt.month == m.month))))
        .toList();
    return [
      Section(
        title: 'No-spend days',
        support:
            '${quiet.length} so far in $name. Only your own spending from ${spending?.displayName ?? 'Spending'} counts.',
        child: NoSpendCalendar(month: month, today: now, noSpendDays: quiet),
      ),
      Section(
        title: 'Month by month',
        support: 'Total spent each month. $name is up to today.',
        child: MonthLine(points),
      ),
      Section(
        title: 'Your month in words',
        child: MonthWords(
          key: ValueKey(month),
          month: month,
          stored: data.summary,
          transactions: data.txs
              .where((t) =>
                  t.occurredAt.year == month.year &&
                  t.occurredAt.month == month.month)
              .toList(),
          accounts: data.accounts,
        ),
      ),
    ];
  }

  String _wheelLabel(PeriodRange range) => switch (range.period) {
        InsightPeriod.week => 'Spent this week',
        InsightPeriod.month =>
          'Spent in ${DateFormat('MMMM').format(range.start)}',
        InsightPeriod.quarter => 'Spent this quarter',
        InsightPeriod.year => 'Spent in ${range.start.year}',
        InsightPeriod.custom => dateRangeLabel(range.start, range.lastDay),
      };

  String? _comparison(PeriodRange range, int now, int before) {
    final change = percentChange(now, before);
    if (change == null) return null;
    final days = daysBetween(range.start, range.end);
    final than = switch (range.period) {
      InsightPeriod.week => 'the same days last week',
      InsightPeriod.month =>
        'the same days in ${DateFormat('MMMM').format(range.previousStart)}',
      InsightPeriod.quarter => 'the same days last quarter',
      InsightPeriod.year => 'the same days in ${range.previousStart.year}',
      InsightPeriod.custom =>
        days == 1 ? 'the day before' : 'the $days days before',
    };
    if (change == 0) return 'Same as $than';
    return '${change.abs()}% ${change < 0 ? 'less' : 'more'} than $than';
  }
}

class _InsightsSkeleton extends StatelessWidget {
  const _InsightsSkeleton();

  @override
  Widget build(BuildContext context) => const Loading(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 24),
            CategoryWheel(
                slices: [], label: '', totalPaise: 0, loading: true),
            SizedBox(height: 22),
            Center(child: Skeleton(width: 250, height: 13)),
            Section(title: 'Where it went', child: SkeletonCard(rows: 4)),
          ],
        ),
      );
}

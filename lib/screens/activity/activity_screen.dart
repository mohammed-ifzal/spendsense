import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/spending.dart';
import '../../models/account.dart';
import '../../models/transaction.dart';
import '../../models/transaction_filter.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';
import 'date_label.dart';
import 'day_list.dart';
import 'filter_sheet.dart';

class ActivityScreen extends StatefulWidget {
  /// Null starts with this month.
  final TransactionFilter? initialFilter;

  const ActivityScreen({super.key, this.initialFilter});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  static const _page = 50;

  late TransactionFilter _filter;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  List<Account> _accounts = const [];
  List<String> _categories = const [];
  List<Transaction>? _txs;

  /// Older entries may exist, so the oldest day loaded may be cut off.
  bool _hasMore = false;
  bool _failed = false;
  bool _loadingMore = false;
  int _load = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _filter = widget.initialFilter ??
        TransactionFilter(
          dateFrom: DateTime(now.year, now.month),
          dateTo: DateTime(now.year, now.month + 1, 0),
        );
    _search.text = _filter.query;
    _scroll.addListener(_onScroll);
    transactionsChanged.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    transactionsChanged.removeListener(_reload);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 400) _more();
  }

  Future<void> _reload() async {
    final load = ++_load;
    final limit = (_txs?.length ?? 0).clamp(_page, 1000);
    setState(() {
      _failed = false;
      _loadingMore = false;
    });
    try {
      final db = SupabaseService.instance;
      final (accounts, categories, txs) = await (
        db.getAccounts(),
        db.getDistinctCategories(),
        db.getTransactions(limit: limit, filter: _filter),
      ).wait.timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(() {
        _accounts = [...accounts]..sort((a, b) =>
            accountSortIndex(a.name).compareTo(accountSortIndex(b.name)));
        _categories = categories;
        _txs = txs;
        _hasMore = txs.length == limit;
      });
    } catch (e) {
      if (!mounted || load != _load) return;
      if (_txs == null) {
        setState(() => _failed = true);
      } else {
        _refreshFailed(e);
      }
    }
  }

  /// Asks for the entries up to the oldest day loaded, so there is no offset
  /// to drift when entries are added or removed.
  Future<void> _more() async {
    final txs = _txs;
    if (_loadingMore || !_hasMore || txs == null || txs.isEmpty) return;
    final load = _load;
    setState(() => _loadingMore = true);
    final oldest = dateOnly(txs.last.occurredAt);
    final seen = {
      for (final t in txs)
        if (dateOnly(t.occurredAt) == oldest) t.id,
    };
    try {
      final limit = (_page + seen.length).clamp(_page, 1000);
      final next = await SupabaseService.instance
          .getTransactions(
              limit: limit, filter: _filter.copyWith(dateTo: oldest))
          .timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      final fresh = next.where((t) => !seen.contains(t.id)).toList();
      setState(() {
        _txs = [...txs, ...fresh];
        _hasMore = next.length == limit && fresh.isNotEmpty;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || load != _load) return;
      setState(() => _loadingMore = false);
      _refreshFailed(e);
    }
  }

  void _refreshFailed(Object e) {
    final cause = e is ParallelWaitError ? 'no connection.' : friendlyError(e);
    showMessage('Couldn’t load entries: $cause', isError: true);
  }

  void _apply(TransactionFilter filter) {
    setState(() {
      _filter = filter;
      _txs = null;
    });
    _reload();
  }

  void _onSearch(String text) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted || text.trim() == _filter.query) return;
      _filter = _filter.copyWith(query: text.trim());
      _reload();
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    _apply(_filter.copyWith(query: ''));
  }

  Future<void> _openFilter() async {
    FocusScope.of(context).unfocus();
    final chosen = await showFilterSheet(context,
        filter: _filter, accounts: _accounts, usedCategories: _categories);
    if (chosen == null || !mounted) return;
    _apply(chosen.copyWith(query: _filter.query));
  }

  @override
  Widget build(BuildContext context) {
    final txs = _txs;
    return AppPage(
      title: 'All activity',
      controller: _scroll,
      onRefresh: _reload,
      slivers: [if (txs != null && txs.isNotEmpty) _list(txs)],
      children: [
        AppTextField(
          controller: _search,
          hint: 'Search notes and categories',
          icon: Icons.search_rounded,
          textInputAction: TextInputAction.search,
          onChanged: _onSearch,
          trailing: _search.text.isEmpty
              ? null
              : AppIconButton(Icons.close_rounded,
                  label: 'Clear search',
                  color: AppColors.muted,
                  size: 20,
                  onTap: _clearSearch),
        ),
        const SizedBox(height: 4),
        ChipWrap(children: _chips()),
        if (txs == null)
          if (_failed)
            ErrorState(what: 'your entries', onRetry: _reload)
          else
            const _ActivitySkeleton()
        else if (txs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: EmptyState(
              title: 'No entries found',
              message: _filter.isEmpty
                  ? 'Entries you add show up here.'
                  : 'Nothing matches your search and filters.',
              action: _filter.isEmpty ? null : 'Clear filters',
              onAction: () {
                _search.clear();
                _apply(const TransactionFilter());
              },
            ),
          ),
      ],
    );
  }

  List<Widget> _chips() {
    Widget remove(String label, TransactionFilter without) => AppChip(label,
        icon: Icons.close_rounded,
        selected: true,
        semanticLabel: 'Remove filter $label',
        onTap: () => _apply(without));

    final account =
        _accounts.where((a) => a.id == _filter.accountId).firstOrNull;
    final labels = {
      for (final c in _filter.categories) categoryStyle(c).label,
    };
    return [
      AppChip('Filter', icon: Icons.tune_rounded, onTap: _openFilter),
      if (_filter.hasDates)
        remove(dateRangeLabel(_filter.dateFrom, _filter.dateTo),
            _filter.copyWith(clearDates: true)),
      if (_filter.accountId != null)
        remove(account?.displayName ?? 'Account',
            _filter.copyWith(clearAccount: true)),
      for (final label in labels)
        remove(
            label,
            _filter.copyWith(categories: {
              for (final c in _filter.categories)
                if (categoryStyle(c).label != label) c,
            })),
    ];
  }

  Widget _list(List<Transaction> txs) {
    final days = groupByDay(txs);
    final names = {for (final a in _accounts) a.id: a.displayName};
    return SliverList.builder(
      itemCount: days.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == days.length) {
          return Center(
              child: TextLink(_loadingMore ? 'Loading' : 'Show more',
                  onTap: _loadingMore ? null : _more));
        }
        final cut = _hasMore && i == days.length - 1;
        return DayGroup(days[i],
            accountNames: names,
            spentPaise: cut ? null : totalSpent(days[i]));
      },
    );
  }
}

class _ActivitySkeleton extends StatelessWidget {
  const _ActivitySkeleton();

  @override
  Widget build(BuildContext context) => const Loading(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 20),
            Align(
                alignment: Alignment.centerLeft,
                child: Skeleton(width: 56, height: 13)),
            SizedBox(height: 8),
            SkeletonRow(),
            SkeletonRow(),
            SizedBox(height: 20),
            Align(
                alignment: Alignment.centerLeft,
                child: Skeleton(width: 80, height: 13)),
            SizedBox(height: 8),
            SkeletonRow(),
            SkeletonRow(),
          ],
        ),
      );
}

import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/account.dart';
import '../../models/transaction_filter.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';

/// The chosen filter (search text untouched), or null when dismissed.
/// [usedCategories] are the stored values, which may differ from the
/// suggestions in case.
Future<TransactionFilter?> showFilterSheet(
  BuildContext context, {
  required TransactionFilter filter,
  required List<Account> accounts,
  required List<String> usedCategories,
}) =>
    showAppSheet<TransactionFilter>(
      context,
      title: 'Filter',
      builder: (_) => _FilterForm(filter, accounts, usedCategories),
    );

String _key(String category) => category.trim().toLowerCase();

class _FilterForm extends StatefulWidget {
  final TransactionFilter filter;
  final List<Account> accounts;
  final List<String> usedCategories;

  const _FilterForm(this.filter, this.accounts, this.usedCategories);

  @override
  State<_FilterForm> createState() => _FilterFormState();
}

class _FilterFormState extends State<_FilterForm> {
  late DateTime? _from = widget.filter.dateFrom;
  late DateTime? _to = widget.filter.dateTo;
  late String? _account = widget.filter.accountId;
  late final Set<String> _categories = widget.filter.categories.map(_key).toSet();

  static (DateTime, DateTime) _months(int first, int last) {
    final now = DateTime.now();
    return (
      DateTime(now.year, now.month + first),
      DateTime(now.year, now.month + last + 1, 0),
    );
  }

  bool _is((DateTime, DateTime) range) =>
      _from != null &&
      _to != null &&
      dateOnly(_from!) == range.$1 &&
      dateOnly(_to!) == range.$2;

  void _preset((DateTime, DateTime) range) => setState(() {
        final on = _is(range);
        _from = on ? null : range.$1;
        _to = on ? null : range.$2;
      });

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final from = _from, to = _to;
    final picked = await pickDateRange(context,
        initial: from == null || to == null || from.isAfter(now)
            ? null
            : DateTimeRange(start: from, end: to.isAfter(now) ? now : to));
    if (picked == null || !mounted) return;
    setState(() {
      _from = picked.start;
      _to = picked.end;
    });
  }

  void _toggle(String key) => setState(() {
        if (!_categories.remove(key)) _categories.add(key);
      });

  void _apply() => Navigator.pop(
        context,
        TransactionFilter(
          dateFrom: _from,
          dateTo: _to,
          accountId: _account,
          categories: {
            ..._categories,
            ...widget.usedCategories
                .where((c) => _categories.contains(_key(c))),
          },
          query: widget.filter.query,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final thisMonth = _months(0, 0);
    final lastMonth = _months(-1, -1);
    final threeMonths = _months(-2, 0);
    final custom = (_from != null || _to != null) &&
        !_is(thisMonth) &&
        !_is(lastMonth) &&
        !_is(threeMonths);
    final keys = <String>{
      ...kCategories,
      ...widget.usedCategories.map(_key),
      ..._categories,
    }..remove('');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Field('Dates',
            child: ChipWrap(children: [
              AppChip('This month',
                  selected: _is(thisMonth), onTap: () => _preset(thisMonth)),
              AppChip('Last month',
                  selected: _is(lastMonth), onTap: () => _preset(lastMonth)),
              AppChip('Last 3 months',
                  selected: _is(threeMonths),
                  onTap: () => _preset(threeMonths)),
              AppChip('Pick dates', selected: custom, onTap: _pickDates),
            ])),
        const SizedBox(height: 20),
        Field('Account',
            child: ChipWrap(children: [
              AppChip('All',
                  selected: _account == null,
                  onTap: () => setState(() => _account = null)),
              for (final a in widget.accounts)
                AppChip(a.displayName,
                    selected: _account == a.id,
                    onTap: () => setState(() => _account = a.id)),
            ])),
        const SizedBox(height: 20),
        Field('Category',
            child: ChipWrap(children: [
              AppChip('All',
                  selected: _categories.isEmpty,
                  onTap: () => setState(_categories.clear)),
              for (final key in keys)
                AppChip(categoryStyle(key).label,
                    icon: categoryStyle(key).icon,
                    selected: _categories.contains(key),
                    onTap: () => _toggle(key)),
            ])),
        const SizedBox(height: 20),
        ButtonPair(
          OutlineButton('Clear',
              onTap: () => setState(() {
                    _from = _to = null;
                    _account = null;
                    _categories.clear();
                  })),
          PrimaryButton('Show entries', onTap: _apply),
        ),
      ],
    );
  }
}

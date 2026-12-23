import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/messages.dart';
import '../../core/money.dart';
import '../../models/category_budget.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';

/// Adds, changes or removes one category's monthly budget.
Future<void> showBudgetSheet(BuildContext context, List<CategoryBudget> budgets,
        {String? category}) =>
    showAppSheet<void>(
      context,
      title: 'Budgets',
      builder: (_) => _BudgetForm(budgets: budgets, category: category),
    );

/// Money in and money moved are not spending, so they take no budget.
const _noBudget = {'transfer', 'adjustment', 'repayment'};

class _BudgetForm extends StatefulWidget {
  final List<CategoryBudget> budgets;
  final String? category;

  const _BudgetForm({required this.budgets, this.category});

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final _amount = TextEditingController();
  List<String> _used = const [];
  String? _category;
  bool _saving = false;
  bool _removing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.category != null) _choose(widget.category!);
    _loadUsed();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _loadUsed() async {
    try {
      final used = await SupabaseService.instance
          .getDistinctCategories()
          .timeout(const Duration(seconds: 20));
      if (mounted) setState(() => _used = used);
    } catch (_) {
      // The standard categories are still offered.
    }
  }

  CategoryBudget? get _existing {
    for (final b in widget.budgets) {
      if (b.category == _category) return b;
    }
    return null;
  }

  void _choose(String category) {
    _category = category;
    _error = null;
    final b = _existing;
    _amount.text =
        b == null ? '' : moneyInput(paiseFromDouble(b.monthlyAmount));
  }

  Future<void> _save() async {
    final paise = paiseFromText(_amount.text);
    if (_category == null) {
      setState(() => _error = 'Pick a category.');
      return;
    }
    if (paise == null || paise <= 0) {
      setState(() => _error = 'Enter an amount above zero.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    await _write(() => SupabaseService.instance.upsertCategoryBudget(
        category: _category!, monthlyAmount: rupeesFromPaise(paise)));
  }

  Future<void> _remove() async {
    setState(() => _removing = true);
    await _write(
        () => SupabaseService.instance.deleteCategoryBudget(_existing!.id));
  }

  Future<void> _write(Future<void> Function() write) async {
    try {
      await write();
      notifyTransactionsChanged();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _removing = false;
          _error = 'Couldn’t save it: ${friendlyError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = {
      ...kCategories,
      ..._used.map((c) => c.toLowerCase()),
      ...widget.budgets.map((b) => b.category),
    }.where((c) => !_noBudget.contains(c) && !isIncomeCategory(c)).toList()
      ..sort((a, b) => categoryOrder(a).compareTo(categoryOrder(b)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'A monthly limit for your own spending. For split bills only your '
          'share counts.',
          style: AppText.support,
        ),
        const SizedBox(height: 16),
        Field(
          'Category',
          child: ChipWrap(children: [
            for (final c in categories)
              AppChip(categoryStyle(c).label,
                  icon: categoryStyle(c).icon,
                  selected: c == _category,
                  onTap: () => setState(() => _choose(c))),
          ]),
        ),
        const SizedBox(height: 11),
        AppTextField(
          label: 'Each month',
          controller: _amount,
          isMoney: true,
          error: _error,
        ),
        if (_existing != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextLink('Remove this budget',
                muted: true, onTap: _removing ? null : _remove),
          ),
        const SizedBox(height: 20),
        ButtonPair(
          OutlineButton('Cancel', onTap: () => Navigator.pop(context)),
          PrimaryButton('Save', onTap: _save, busy: _saving),
        ),
      ],
    );
  }
}

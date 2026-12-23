import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/spending.dart';
import '../../models/account.dart';
import '../../models/category_budget.dart';
import '../../models/recurring_payment.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';
import 'bill_actions.dart';
import 'bill_sheets.dart';
import 'budget_sheet.dart';

class PlanTab extends StatefulWidget {
  const PlanTab({super.key});

  @override
  State<PlanTab> createState() => _PlanTabState();
}

class _PlanData {
  final List<RecurringPayment> bills;
  final List<CategoryBudget> budgets;
  final Map<String, int> spent;
  final List<Account> accounts;

  const _PlanData(this.bills, this.budgets, this.spent, this.accounts);
}

class _PlanTabState extends State<PlanTab> {
  _PlanData? _data;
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
      final service = SupabaseService.instance;
      final (bills, budgets, txs, accounts) = await (
        service.getRecurringPayments(),
        service.getCategoryBudgets(),
        service.getTransactionsForMonth(DateTime.now()),
        service.getAccounts(),
      ).wait.timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(() => _data =
          _PlanData(bills, budgets, spentByCategory(txs), accounts));
    } catch (_) {
      if (!mounted || load != _load) return;
      if (_data == null) {
        setState(() => _failed = true);
      } else {
        showMessage('Couldn’t refresh. Check your connection.', isError: true);
      }
    }
  }

  String? _accountName(String? id) {
    for (final a in _data!.accounts) {
      if (a.id == id) return a.displayName;
    }
    return null;
  }

  Future<void> _openBill(RecurringPayment bill) async {
    final action =
        await showBillDetails(context, bill, _accountName(bill.accountId));
    if (!mounted || action == null) return;
    switch (action) {
      case BillAction.pay:
        await logRecurringPayment(context, bill, _data!.accounts);
      case BillAction.edit:
        await showBillSheet(context, existing: bill);
      case BillAction.stop:
        await stopBill(context, bill);
    }
  }

  @override
  Widget build(BuildContext context) => AppPage.tab(
        title: 'Plan',
        onRefresh: _reload,
        children: _data != null
            ? _content(_data!)
            : _failed
                ? [ErrorState(what: 'your plan', onRetry: _reload)]
                : const [_PlanLoading()],
      );

  List<Widget> _content(_PlanData data) {
    final now = DateTime.now();
    final left = billsLeftThisMonth(data.bills, now);
    final bills = [...data.bills.where((b) => b.active)]
      ..sort((a, b) => a.nextDue.compareTo(b.nextDue));
    final budgets = [...data.budgets]..sort((a, b) =>
        categoryOrder(a.category).compareTo(categoryOrder(b.category)));
    return [
      const SizedBox(height: 12),
      HeroBlock(
        label: 'Bills left this month',
        paise: left.fold(0, (sum, b) => sum + b.paise),
        support: _support(left, now),
      ),
      Section(
        title: 'Upcoming bills',
        link: bills.isEmpty ? null : 'Add bill',
        onLink: () => showBillSheet(context),
        child: bills.isEmpty
            ? _EmptyCard(
                title: 'No bills yet',
                message:
                    'Add rent, recharges or subscriptions to see what’s left to pay.',
                action: 'Add a bill',
                onAction: () => showBillSheet(context),
              )
            : AppCard(
                children: [
                  for (final (i, bill) in bills.indexed)
                    _BillRow(
                      bill: bill,
                      account: _accountName(bill.accountId),
                      onTap: () => _openBill(bill),
                      onPay: i == 0
                          ? () => logRecurringPayment(
                              context, bill, data.accounts)
                          : null,
                    ),
                ],
              ),
      ),
      Section(
        title: 'Budgets',
        link: budgets.isEmpty ? null : 'Edit',
        onLink: () => showBudgetSheet(context, data.budgets),
        support: budgets.isEmpty
            ? null
            : 'What you’ve spent against your limit for '
                '${DateFormat('MMMM').format(now)}.',
        child: budgets.isEmpty
            ? _EmptyCard(
                title: 'No budgets yet',
                message:
                    'Set a monthly limit for a category and see how you’re doing.',
                action: 'Add a budget',
                onAction: () => showBudgetSheet(context, data.budgets),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, b) in budgets.indexed) ...[
                    if (i > 0) const AppDivider(),
                    _BudgetRow(
                      budget: b,
                      spent: data.spent[b.category.toLowerCase()] ?? 0,
                      first: i == 0,
                      onTap: () => showBudgetSheet(context, data.budgets,
                          category: b.category),
                    ),
                  ],
                ],
              ),
      ),
    ];
  }

  /// "2 bills to pay by 31 December, both from Daily."
  String _support(List<DueBill> left, DateTime now) {
    if (left.isEmpty) return 'Nothing left to pay this month.';
    final count = left.length;
    final end = dayMonth(DateTime(now.year, now.month + 1, 0), now: now);
    final head = '$count ${count == 1 ? 'bill' : 'bills'} to pay by $end';
    final names = {for (final b in left) _accountName(b.payment.accountId)};
    if (names.contains(null)) return '$head.';
    if (names.length > 1) return '$head, from ${names.length} accounts.';
    final which = count == 1
        ? ''
        : count == 2
            ? 'both '
            : 'all ';
    return '$head, ${which}from ${names.single}.';
  }
}

class _BillRow extends StatelessWidget {
  final RecurringPayment bill;
  final String? account;
  final VoidCallback onTap;

  /// Only the next bill has the button.
  final VoidCallback? onPay;

  const _BillRow({
    required this.bill,
    required this.account,
    required this.onTap,
    required this.onPay,
  });

  @override
  Widget build(BuildContext context) {
    final overdue = daysBetween(DateTime.now(), bill.nextDue) < 0;
    final row = ListRow(
      leading: SizedBox(
        width: 40,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Text('${bill.nextDue.day}',
                  style: AppText.entry.copyWith(
                      fontWeight: AppText.bodyStrong.fontWeight,
                      fontVariations: AppText.bodyStrong.fontVariations)),
              Text(DateFormat('MMM').format(bill.nextDue),
                  style: AppText.small),
            ],
          ),
        ),
      ),
      title: bill.name,
      subtitle: overdue
          ? dueText(bill.nextDue)
          : [
              cadenceLabel(bill.cadence),
              if (account != null) 'from $account',
            ].join(', '),
      amount: money(paiseFromDouble(bill.amount)),
      chevron: true,
      onTap: onTap,
    );
    if (onPay == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.fromLTRB(52, 4, 0, 16),
          child: OutlineButton('Log payment', onTap: onPay),
        ),
      ],
    );
  }
}

class _BudgetRow extends StatelessWidget {
  final CategoryBudget budget;
  final int spent;
  final bool first;
  final VoidCallback onTap;

  const _BudgetRow({
    required this.budget,
    required this.spent,
    required this.first,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final limit = paiseFromDouble(budget.monthlyAmount);
    final over = spent > limit;
    final style = categoryStyle(budget.category);
    final headline =
        '${money((limit - spent).abs())} ${over ? 'over' : 'left'}';
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.only(top: first ? 4 : 16, bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryTile(budget.category),
                const SizedBox(width: 12),
                // The name keeps its width; large amounts shrink instead.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(style.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodyStrong),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (over) ...[
                              const Icon(Icons.error_outline_rounded,
                                  size: 18, color: AppColors.over),
                              const SizedBox(width: 6),
                            ],
                            Text(headline,
                                style: over
                                    ? AppText.bodyStrong
                                        .copyWith(color: AppColors.over)
                                    : AppText.bodyStrong),
                          ],
                        ),
                        Text('${money(spent)} of ${money(limit)}',
                            style: AppText.small),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ProgressTrack(
              value: limit <= 0 ? 0 : spent / limit,
              color: style.fill,
              over: over,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String title;
  final String message;
  final String action;
  final VoidCallback onAction;

  const _EmptyCard({
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) => AppCard.box(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: AppText.bodyStrong),
            const SizedBox(height: 4),
            Text(message, style: AppText.support),
            const SizedBox(height: 16),
            PrimaryButton(action, onTap: onAction),
          ],
        ),
      );
}

class _PlanLoading extends StatelessWidget {
  const _PlanLoading();

  @override
  Widget build(BuildContext context) => const Loading(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 12),
            SkeletonHero('Bills left this month', lines: 1),
            Section(title: 'Upcoming bills', child: SkeletonCard(rows: 4)),
            Section(title: 'Budgets', child: SkeletonCard(rows: 3)),
          ],
        ),
      );
}

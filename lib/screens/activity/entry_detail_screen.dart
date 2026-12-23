import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/account.dart';
import '../../models/person.dart';
import '../../models/transaction.dart';
import '../../services/entry_actions.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';
import '../people/person_screen.dart';
import '../plan/bill_sheets.dart';
import '../transactions/transaction_form_screen.dart';

class EntryDetailScreen extends StatefulWidget {
  final Transaction tx;

  const EntryDetailScreen({super.key, required this.tx});

  @override
  State<EntryDetailScreen> createState() => _EntryDetailScreenState();
}

class _EntryDetailScreenState extends State<EntryDetailScreen> {
  late Transaction _tx = widget.tx;
  List<Account>? _accounts;
  List<TransactionPersonLink>? _links;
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
      final db = SupabaseService.instance;
      final (accounts, links) = await (
        db.getAccounts(),
        db.getTransactionPeople(_tx.id),
      ).wait.timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(() {
        _accounts = accounts;
        _links = links;
      });
    } catch (e) {
      if (!mounted || load != _load) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _edit() async {
    final accounts = _accounts;
    if (accounts == null) {
      if (_failed) _reload();
      showMessage('Couldn’t load your accounts yet. Try again in a moment.',
          isError: true);
      return;
    }
    final saved = await Navigator.of(context).push<Transaction>(instantRoute(
        TransactionFormScreen(accounts: accounts, existing: _tx)));
    if (saved == null || !mounted) return;
    setState(() => _tx = saved);
    _reload();
  }

  Future<void> _delete() async {
    final gone = await confirmAndDeleteEntry(context, _tx);
    if (gone && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final tx = _tx;
    final account =
        _accounts?.where((a) => a.id == tx.accountId).firstOrNull?.displayName;
    final paise = amountPaise(tx);
    final spending =
        !tx.isCredit && tx.isSpendOrIncome && tx.category != 'repayment';
    final shares =
        _links?.where((l) => l.kind == SettleKind.share).toList() ?? const [];
    return AppPage(
      title: 'Entry',
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: TextLink('Edit', onTap: _edit, alignEnd: true),
        ),
      ],
      children: [
        _EntryHeading(tx),
        const SizedBox(height: 12),
        if (tx.isCredit)
          _CreditAmount(paise)
        else
          HeroAmount(paise, minus: true),
        const SizedBox(height: 12),
        Text(_sentence(tx, account ?? 'your account'), style: AppText.support),
        const SizedBox(height: 20),
        AppCard(
          children: [
            KeyValueRow('Type', tx.isCredit ? 'Money in' : 'Money out'),
            KeyValueRow('Category', categoryStyle(tx.category).label),
            KeyValueRow('Account', account ?? ''),
            if (tx.isSplit) KeyValueRow('Your share', money(ownPaise(tx))),
          ],
        ),
        if (shares.isNotEmpty)
          Section(title: 'Shared with', child: _SharedWith(shares))
        else if (tx.isSplit && _links == null)
          Section(
            title: 'Shared with',
            link: _failed ? 'Try again' : null,
            onLink: _reload,
            child: _failed
                ? const InlineNote('Couldn’t load who shared it.')
                : const Loading(child: SkeletonCard(rows: 2)),
          ),
        const SizedBox(height: AppSpace.section),
        AppCard(
          children: [
            if (spending)
              ActionRow('Make this a recurring bill',
                  icon: Icons.event_repeat_outlined,
                  onTap: () => showBillSheet(context, from: tx)),
            ActionRow('Delete entry',
                icon: Icons.delete_outline_rounded, onTap: _delete),
          ],
        ),
      ],
    );
  }

  /// What the entry did to the money, in one sentence.
  static String _sentence(Transaction tx, String account) {
    final amount = money(amountPaise(tx));
    final into = tx.isCredit ? 'came into' : 'left';
    if (tx.isAdjustment) {
      return 'This corrects the $account balance by '
          '${signedMoney(amountPaise(tx), credit: tx.isCredit)}. '
          'It isn’t spending or income.';
    }
    if (tx.category == 'transfer') {
      return '$amount $into $account, moved between your own accounts. '
          'It isn’t spending or income.';
    }
    if (tx.isSplit) {
      return '$amount $into $account. Only your ${money(ownPaise(tx))} share '
          'counts as your spending.';
    }
    if (tx.category == 'repayment') {
      return tx.isCredit
          ? '$amount came into $account as a repayment.'
          : '$amount left $account to pay someone back.';
    }
    return tx.isCredit
        ? '$amount came into $account.'
        : '$amount left $account and counts as your spending.';
  }
}

class _EntryHeading extends StatelessWidget {
  final Transaction tx;
  const _EntryHeading(this.tx);

  @override
  Widget build(BuildContext context) {
    final date = tx.occurredAt;
    final day = dayHeading(date);
    final recent = daysBetween(date, DateTime.now());
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          CategoryTile(tx.category),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entryTitle(tx), style: AppText.bodyStrong),
                Text(recent == 0 || recent == 1 ? '$day, ${dayMonth(date)}' : day,
                    style: AppText.small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A hero amount for money in: signed, in the income colour.
class _CreditAmount extends StatelessWidget {
  final int paise;
  const _CreditAmount(this.paise);

  @override
  Widget build(BuildContext context) {
    final side = heroSideStyle(AppText.hero);
    final (whole, part) = splitMoney(paise);
    return Semantics(
      label: signedMoney(paise, credit: true),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: '+$kRupeeSymbol', style: side),
            const WidgetSpan(child: SizedBox(width: 4)),
            TextSpan(text: whole),
            TextSpan(text: '.$part', style: side),
          ]),
          style: AppText.hero.copyWith(color: AppColors.income),
          maxLines: 1,
          softWrap: false,
        ),
      ),
    );
  }
}

class _SharedWith extends StatelessWidget {
  final List<TransactionPersonLink> shares;
  const _SharedWith(this.shares);

  @override
  Widget build(BuildContext context) => AppCard(
        children: [
          for (final share in shares)
            ListRow(
              leading: PersonTile(share.personName),
              title: share.personName,
              subtitle: share.settled
                  ? 'Settled'
                  : share.direction == SettleDirection.owesMe
                      ? 'Owes you'
                      : 'You owe',
              amount: money(share.amountPaise),
              amountColor:
                  !share.settled && share.direction == SettleDirection.owesMe
                      ? AppColors.income
                      : AppColors.text,
              chevron: true,
              onTap: () => openPage(
                  context,
                  PersonScreen(
                      personId: share.personId, name: share.personName)),
            ),
        ],
      );
}

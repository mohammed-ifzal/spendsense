import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../models/account.dart';
import '../../models/person.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import '../activity/entry_detail_screen.dart';
import 'people_widgets.dart';

class PersonScreen extends StatefulWidget {
  final String personId;
  final String name;

  const PersonScreen({super.key, required this.personId, required this.name});

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  PersonHistory? _history;
  List<Account> _accounts = const [];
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
      final (people, accounts) = await (
        service.getPeopleHistory(personId: widget.personId),
        service.getAccounts(),
      ).wait.timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(() {
        _history = people.firstOrNull ??
            PersonHistory(
                personId: widget.personId,
                name: widget.name,
                entries: const []);
        _accounts = accounts;
      });
    } catch (_) {
      if (!mounted || load != _load) return;
      if (_history == null) {
        setState(() => _failed = true);
      } else {
        showMessage('Couldn’t refresh. Check your connection.', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.name,
        onRefresh: _reload,
        children: _history != null
            ? _content(_history!)
            : _failed
                ? [ErrorState(what: 'who owes what', onRetry: _reload)]
                : const [
                    Loading(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SkeletonHero('Balance', width: 150, lines: 1),
                          Section(
                              title: 'Still open',
                              child: SkeletonCard(rows: 2)),
                        ],
                      ),
                    ),
                  ],
      );

  List<Widget> _content(PersonHistory history) {
    final settlement = history.settlement;
    final net = settlement.netPaise;
    final open = history.open;
    final earlier = history.earlier;
    return [
      HeroBlock(
        label: net > 0
            ? '${widget.name} owes you'
            : net < 0
                ? 'You owe ${widget.name}'
                : 'All settled up',
        paise: net.abs(),
        support: _support(history),
      ),
      if (net != 0) ...[
        const SizedBox(height: 20),
        SettleActions(settlement),
        const SizedBox(height: 12),
        Text(
          'Record repayment when ${net > 0 ? 'money arrives' : 'you pay them'}. '
          'Mark settled only clears the note, no balance changes.',
          style: AppText.small,
        ),
      ],
      if (open.isNotEmpty)
        Section(
          title: 'Still open',
          child: AppCard(children: [
            for (final e in open) _openRow(e, net),
          ]),
        ),
      if (earlier.isNotEmpty)
        Section(
          title: 'Earlier',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final e in earlier) _earlierRow(e)],
          ),
        ),
    ];
  }

  String? _support(PersonHistory history) {
    if (history.isSettled) {
      final at = history.lastSettledAt;
      return at == null ? null : 'Last settled ${dayMonth(at)}.';
    }
    final count = history.open.length;
    if (count == 0) return 'Left over after repayments.';
    final bills = 'From $count shared ${count == 1 ? 'bill' : 'bills'}';
    final partly = history.entries.any((e) => e.isRepayment && !e.settled);
    return partly ? '$bills, less what’s been paid back.' : '$bills.';
  }

  Widget _openRow(PersonEntry e, int net) {
    final tx = e.transaction;
    // Only worth saying when this one runs against the balance above.
    final mine = e.direction == SettleDirection.iOwe;
    final against = net != 0 && mine == (net > 0);
    return ListRow(
      leading: tx == null
          ? const IconTile(Icons.north_east_rounded)
          : CategoryTile(tx.category),
      title: e.title,
      subtitle: against
          ? '${dayShort(e.date)}, ${mine ? 'you owe this' : 'owed to you'}'
          : dayShort(e.date),
      amount: money(e.amountPaise),
      chevron: tx != null,
      onTap: tx == null
          ? null
          : () => openPage(context, EntryDetailScreen(tx: tx)),
    );
  }

  Widget _earlierRow(PersonEntry e) {
    final tx = e.transaction;
    final paidByMe = e.direction == SettleDirection.iOwe;
    String? account;
    for (final a in _accounts) {
      if (a.id == tx?.accountId) account = a.displayName;
    }
    return ListRow(
      leading: e.isRepayment
          ? IconTile(paidByMe
              ? Icons.north_east_rounded
              : Icons.south_west_rounded)
          : tx == null
              ? const IconTile(Icons.north_east_rounded)
              : CategoryTile(tx.category),
      title: e.isRepayment
          ? (paidByMe ? 'You paid back' : 'Paid you back')
          : e.title,
      subtitle: e.isRepayment && account != null
          ? '${dayShort(e.date)}, ${paidByMe ? 'from' : 'into'} $account'
          : dayShort(e.date),
      amount: money(e.amountPaise),
      minHeight: 60,
    );
  }
}

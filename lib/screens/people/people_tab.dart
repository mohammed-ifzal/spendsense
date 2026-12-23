import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/format.dart';
import '../../models/person.dart';
import '../../services/quick_entry_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'people_sheets.dart';
import 'people_widgets.dart';
import 'person_screen.dart';

class PeopleTab extends StatefulWidget {
  const PeopleTab({super.key});

  @override
  State<PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<PeopleTab> {
  List<PersonHistory>? _people;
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
      final people = await SupabaseService.instance
          .getPeopleHistory()
          .timeout(const Duration(seconds: 20));
      if (!mounted || load != _load) return;
      setState(() => _people = people);
    } catch (_) {
      if (!mounted || load != _load) return;
      if (_people == null) {
        setState(() => _failed = true);
      } else {
        showMessage('Couldn’t refresh. Check your connection.', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppPage.tab(
        title: 'People',
        onRefresh: _reload,
        children: _people != null
            ? _people!.isEmpty
                ? const [_NoSharedBills()]
                : _content(_people!)
            : _failed
                ? [ErrorState(what: 'who owes what', onRetry: _reload)]
                : const [_PeopleLoading()],
      );

  List<Widget> _content(List<PersonHistory> people) {
    final balances = [for (final p in people) (p, p.settlement)];
    // Largest first, then by name so equal amounts don't shuffle.
    int bySize((PersonHistory, PersonSettlement) a,
        (PersonHistory, PersonSettlement) b) {
      final size = b.$2.netPaise.abs().compareTo(a.$2.netPaise.abs());
      return size != 0 ? size : a.$1.name.compareTo(b.$1.name);
    }

    final owesMe = balances.where((b) => b.$2.netPaise > 0).toList()
      ..sort(bySize);
    final iOwe = balances.where((b) => b.$2.netPaise < 0).toList()
      ..sort(bySize);
    final settled = balances.where((b) => b.$2.netPaise == 0).toList();
    final collect = owesMe.fold(0, (sum, b) => sum + b.$2.netPaise);
    final pay = iOwe.fold(0, (sum, b) => sum - b.$2.netPaise);
    final overall = collect - pay;
    return [
      const SizedBox(height: 12),
      HeroBlock(
        label: overall > 0
            ? 'Overall, you’re owed'
            : overall < 0
                ? 'Overall, you owe'
                : 'All settled up',
        paise: overall.abs(),
        support: 'What friends owe you, less what you owe them.',
        child: collect == 0 && pay == 0
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      image: true,
                      label: '${money(collect)} to collect, '
                          '${money(pay)} to pay',
                      child: BalanceBar(collectPaise: collect, payPaise: pay),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _Total(collect, 'to collect', AppColors.income,
                            CrossAxisAlignment.start),
                        _Total(pay, 'to pay', AppColors.text,
                            CrossAxisAlignment.end),
                      ],
                    ),
                  ],
                ),
              ),
      ),
      if (owesMe.isNotEmpty)
        Section(
          title: 'They owe you',
          support: 'Tap a name when they pay you back.',
          child: AppCard(children: [
            for (final (p, s) in owesMe)
              _personRow(p, s, color: AppColors.income),
          ]),
        ),
      Section(
        title: 'You owe',
        link: 'I owe someone',
        onLink: () => showOweSomeoneSheet(context),
        child: iOwe.isEmpty
            ? const Text('You don’t owe anyone.', style: AppText.support)
            : AppCard(children: [
                for (final (i, (p, s)) in iOwe.indexed)
                  if (i == 0)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _personRow(p, s),
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 16),
                          child: SettleActions(s),
                        ),
                      ],
                    )
                  else
                    _personRow(p, s),
              ]),
      ),
      if (settled.isNotEmpty)
        Section(
          title: 'Settled',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (p, _) in settled)
                ListRow(
                  leading: PersonTile(p.name, muted: true),
                  title: p.name,
                  titleColor: AppColors.muted,
                  subtitle: _settledOn(p.lastSettledAt),
                  chevron: true,
                  minHeight: 60,
                  onTap: () => _open(p),
                ),
            ],
          ),
        ),
    ];
  }

  Widget _personRow(PersonHistory p, PersonSettlement s,
          {Color color = AppColors.text}) =>
      ListRow(
        leading: PersonTile(p.name),
        title: p.name,
        subtitle: p.openSummary,
        amount: money(s.netPaise.abs()),
        amountColor: color,
        chevron: true,
        onTap: () => _open(p),
      );

  void _open(PersonHistory p) =>
      openPage(context, PersonScreen(personId: p.personId, name: p.name));

  String _settledOn(DateTime? at) {
    if (at == null) return 'Nothing open';
    final day = dayShort(at);
    return day == 'Today' || day == 'Yesterday'
        ? 'Settled ${day.toLowerCase()}'
        : 'Settled on $day';
  }
}

class _Total extends StatelessWidget {
  final int paise;
  final String label;
  final Color color;
  final CrossAxisAlignment align;

  const _Total(this.paise, this.label, this.color, this.align);

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: align,
        children: [
          Text(money(paise), style: AppText.bodyStrong.copyWith(color: color)),
          Text(label, style: AppText.small),
        ],
      );
}

class _NoSharedBills extends StatelessWidget {
  const _NoSharedBills();

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          const Text('No shared bills yet', style: AppText.section),
          const SizedBox(height: 6),
          Text(
            'When you pay for others, split the bill and it shows up here '
            'until they pay you back.',
            style: AppText.body.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          AppCard(children: [
            const ListRow(
              leading: IconTile(Icons.call_split_rounded),
              title: 'I paid for others',
              subtitle: 'Add an entry and split it',
              chevron: true,
              onTap: QuickEntryService.openQuickEntry,
            ),
            ListRow(
              leading: const IconTile(Icons.north_east_rounded),
              title: 'Someone paid for me',
              subtitle: 'Note what you owe them',
              chevron: true,
              onTap: () => showOweSomeoneSheet(context),
            ),
          ]),
        ],
      );
}

class _PeopleLoading extends StatelessWidget {
  const _PeopleLoading();

  @override
  Widget build(BuildContext context) => const Loading(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 12),
            Text('Overall', style: AppText.body),
            SizedBox(height: 14),
            Skeleton(width: 150, height: 46, radius: 10),
            SizedBox(height: 18),
            Skeleton(width: 270, height: 13),
            SizedBox(height: 22),
            Skeleton(height: 8, width: double.infinity, radius: 4),
            Section(title: 'They owe you', child: SkeletonCard(rows: 3)),
            Section(title: 'You owe', child: SkeletonCard(rows: 1)),
          ],
        ),
      );
}

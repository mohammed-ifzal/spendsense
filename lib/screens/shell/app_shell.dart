import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../services/ledger_sync.dart';
import '../../services/quick_entry_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import '../home/home_tab.dart';
import '../insights/insights_tab.dart';
import '../people/people_tab.dart';
import '../plan/plan_tab.dart';

/// The four tabs and the bottom bar. Every tab stays alive, so each keeps its
/// scroll position.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// Built on first visit, so opening the app loads one tab, not four.
  final _visited = <AppTab>{};

  @override
  void initState() {
    super.initState();
    currentTab.value = AppTab.home;
    LedgerSync.start();
  }

  static Widget _page(AppTab tab) => switch (tab) {
        AppTab.home => const HomeTab(),
        AppTab.insights => const InsightsTab(),
        AppTab.plan => const PlanTab(),
        AppTab.people => const PeopleTab(),
      };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: currentTab,
        builder: (context, tab, _) {
          _visited.add(tab);
          return PopScope(
            // Back goes to Home first, then leaves the app.
            canPop: tab == AppTab.home,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) currentTab.value = AppTab.home;
            },
            child: Scaffold(
              backgroundColor: AppColors.base,
              body: TabFade(
                tab: tab,
                child: IndexedStack(
                  index: tab.index,
                  sizing: StackFit.expand,
                  children: [
                    for (final t in AppTab.values)
                      _visited.contains(t)
                          ? TickerMode(enabled: t == tab, child: _page(t))
                          : const SizedBox.shrink(),
                  ],
                ),
              ),
              bottomNavigationBar: AppNavBar(
                current: tab,
                onTab: (t) => currentTab.value = t,
                onAdd: QuickEntryService.openQuickEntry,
              ),
            ),
          );
        },
      );
}

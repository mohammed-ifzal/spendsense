import 'package:flutter/material.dart';

/// Bumped whenever anything in the ledger, bills, budgets or people changes,
/// so every open screen knows to reload.
final ValueNotifier<int> transactionsChanged = ValueNotifier<int>(0);

void notifyTransactionsChanged() => transactionsChanged.value++;

enum AppTab { home, insights, plan, people }

/// The tab on screen. Set it to switch tabs from anywhere.
final ValueNotifier<AppTab> currentTab = ValueNotifier(AppTab.home);

/// So the Quick Settings Tile, widget and reminders can open screens from
/// outside the widget tree.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// A short message at the bottom. Outlives the screen that shows it.
void showMessage(String text, {bool isError = false, SnackBarAction? action}) {
  appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      persist: false,
      content: Row(
        children: [
          if (isError) ...[
            const Icon(Icons.error_outline_rounded, size: 20),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(text)),
        ],
      ),
      action: action,
    ));
}

// The money smokes, tapped through the real screens against the demo server.
//   flutter test --no-pub tool/flows.dart
import 'package:finance_tracker/core/app_events.dart';
import 'package:finance_tracker/services/quick_entry_service.dart';
import 'package:finance_tracker/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'demo_main.dart' as demo;
import 'shots.dart' hide main;

double balance(String account) =>
    (demo.db['accounts']!.firstWhere((a) => a['id'] == account)['starting_balance'] as num) +
    demo.moved(account);
List<Map<String, dynamic>> rows(String table) => demo.db[table]!;
Finder field(String label) => find.descendant(
    of: find.widgetWithText(AppTextField, label), matching: find.byType(TextField));

void flow(String name, Future<void> Function(WidgetTester t) go) =>
    testWidgets(name, (t) async {
      await http.runWithClient(() async {
        await open(t, height: 1700);
        await go(t);
      }, () => demo.demoClient);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });

Future<void> goTo(WidgetTester t, AppTab tab) async {
  currentTab.value = tab;
  await settle(t);
}

Future<void> write(WidgetTester t, String text) async {
  await tap(t, find.bySemanticsLabel('Add'));
  await t.enterText(find.byType(TextField), text);
  await tap(t, find.text('Continue'));
}

void main() {
  initShots();
  setUpAll(() => QuickEntryService.init(appNavigatorKey));

  flow('S3 split from a sentence', (t) async {
    final before = balance('spending'), links = rows('transaction_people').length;
    await write(t, 'paid 500 for dinner, split 5 ways, my share 100');
    for (final n in ['Meera', 'Rahul', 'Aisha', 'Kabir']) {
      await tap(t, find.text(n));
    }
    expect(rows('transaction_people').length, links, reason: 'nothing saved yet');
    await tap(t, find.text('Save'));
    final tx = rows('transactions').last;
    expect((tx['amount'], tx['own_share'], tx['split_count']), (500, 100, 5));
    final mine = rows('transaction_people').where((l) => l['transaction_id'] == tx['id']);
    expect(mine.map((l) => l['amount']), [100, 100, 100, 100]);
    expect(balance('spending'), before - 500);
    expect(find.text('Check and save'), findsNothing);
  });

  flow('several entries, one transfer', (t) async {
    final spending = balance('spending'), savings = balance('savings');
    final n = rows('transactions').length;
    await write(t, 'metro card 200, chai 20, moved 2000 from savings to spending');
    await tap(t, find.text('Save all'));
    expect(rows('transactions').length, n + 4);
    expect(balance('spending'), spending - 220 + 2000);
    expect(balance('savings'), savings - 2000);
  });

  flow('S4 by hand, S5 wrong split is blocked', (t) async {
    final before = balance('spending'), n = rows('transactions').length;
    await tap(t, find.bySemanticsLabel('Add'));
    await tap(t, find.text('Use a form'));
    await t.enterText(find.byType(TextField).first, '149.50');
    await tap(t, find.text('Shopping'));
    await tap(t, find.text('Split this bill'));
    await tap(t, find.text('Meera').last);
    await tap(t, find.text('Done'));
    await t.enterText(find.byType(TextField).at(2), '50');
    await t.enterText(find.byType(TextField).at(3), '50');
    await settle(t);
    expect(find.text('₹49.50 still to share'), findsOneWidget);
    await tap(t, find.text('Save'));
    expect(rows('transactions').length, n, reason: 'blocked');
    await tap(t, find.text('Split this bill'));
    await tap(t, find.text('Save'));
    expect(rows('transactions').length, n + 1);
    expect(rows('transactions').last['is_split'], false);
    expect(balance('spending'), before - 149.5);
  });

  flow('S6 repayment: part, then the rest', (t) async {
    final before = balance('spending');
    await goTo(t, AppTab.people);
    await tap(t, find.text('Meera'));
    await tap(t, find.text('Record repayment'));
    await tap(t, find.byIcon(Icons.edit_outlined));
    await t.enterText(find.byType(TextField).last, '400');
    await settle(t);
    expect(find.text('That’s more than the ₹350.00 owed.'), findsOneWidget);
    await tap(t, find.text('Record'));
    expect(balance('spending'), before, reason: 'more than owed is refused');
    await t.enterText(find.byType(TextField).last, '150');
    await settle(t);
    await tap(t, find.text('Record ₹150.00'));
    expect(balance('spending'), before + 150);
    expect(find.bySemanticsLabel('₹200.00'), findsWidgets);
    await tap(t, find.text('Record repayment'));
    await tap(t, find.text('Record ₹200.00'));
    expect(balance('spending'), before + 350);
    expect(rows('transaction_people').where((l) => l['person_id'] == 'Meera' && l['settled'] == false), isEmpty);
  });

  flow('S6 paying someone back', (t) async {
    final before = balance('spending');
    await goTo(t, AppTab.people);
    await tap(t, find.text('Record repayment'));
    await tap(t, find.text('Record ₹240.00'));
    expect(balance('spending'), before - 240);
    expect(rows('transactions').last['direction'], 'debit');
  });

  flow('mark settled moves no money', (t) async {
    final before = balance('spending'), n = rows('transactions').length;
    await goTo(t, AppTab.people);
    await tap(t, find.text('Mark settled'));
    await tap(t, find.text('Mark settled').last);
    expect(balance('spending'), before);
    expect(rows('transactions').length, n);
    expect(rows('transaction_people').where((l) => l['person_id'] == 'Priya' && l['settled'] == false), isEmpty);
  });

  flow('I owe someone', (t) async {
    final n = rows('transactions').length;
    await goTo(t, AppTab.people);
    await tap(t, find.text('I owe someone'));
    await t.enterText(find.byType(TextField).at(0), 'Zoya');
    await t.enterText(find.byType(TextField).at(1), '75.25');
    await t.enterText(find.byType(TextField).at(2), 'Cab to the airport');
    await settle(t);
    await tap(t, find.text('Save'));
    final l = rows('transaction_people').last;
    expect((l['amount'], l['direction'], l['transaction_id']), (75.25, 'i_owe', null));
    expect(l['note'], 'Cab to the airport');
    expect(find.text('Cab to the airport'), findsWidgets);
    expect(rows('transactions').length, n);
  });

  flow('log a bill', (t) async {
    final before = balance('spending');
    await goTo(t, AppTab.plan);
    await tap(t, find.text('Log payment'));
    await tap(t, find.text('Save'));
    expect(balance('spending'), before - 349);
    final b = rows('recurring_payments').firstWhere((r) => r['name'] == 'Phone recharge');
    // The same day a month on, or the last day of a shorter month.
    final was = DateTime.now().add(const Duration(days: 4));
    final next = DateTime.parse(b['next_due'] as String);
    expect((next.year * 12 + next.month) - (was.year * 12 + was.month), 1);
    expect(b['last_paid_transaction_id'], rows('transactions').last['id']);
  });

  flow('add a bill, set a budget', (t) async {
    await goTo(t, AppTab.plan);
    await tap(t, find.text('Add bill'));
    await t.enterText(field('Name'), 'Gym');
    await t.enterText(field('Amount'), '999');
    await settle(t);
    await tap(t, find.text('Save'));
    expect(rows('recurring_payments').last['name'], 'Gym');
    expect(rows('recurring_payments').last['amount'], 999);
  });

  flow('S8 delete asks, undo restores the split', (t) async {
    final before = balance('spending');
    await tap(t, find.text('Team dinner'));
    await tap(t, find.text('Delete entry'));
    expect(balance('spending'), before, reason: 'only asks');
    await tap(t, find.text('Delete'));
    expect(balance('spending'), before + 500);
    await tap(t, find.text('Undo'));
    expect(balance('spending'), before);
    expect(rows('transaction_people').where((l) => l['amount'] == 100 && l['direction'] == 'owes_me').length, 4);
  });

  flow('editing a split keeps the shares', (t) async {
    await tap(t, find.text('Team dinner'));
    await tap(t, find.text('Edit'));
    await tap(t, find.text('Savings'));
    await tap(t, find.text('Save'));
    final tx = rows('transactions').firstWhere((r) => r['note'] == 'Team dinner');
    expect((tx['account_id'], tx['amount'], tx['own_share']), ('savings', 500, 100));
    expect(rows('transaction_people').where((l) => l['transaction_id'] == tx['id']).length, 4);
  });

  flow('balance correction is a visible entry', (t) async {
    final start = rows('accounts').firstWhere((a) => a['id'] == 'spending')['starting_balance'];
    await tap(t, find.bySemanticsLabel('Settings'));
    await tap(t, find.text('Spending'));
    await tap(t, find.text('Balance doesn’t match your bank?'));
    await t.enterText(find.byType(TextField).last, '18000');
    await settle(t);
    await tap(t, find.text('Save').last);
    expect(balance('spending'), 18000);
    expect(rows('transactions').last['source'], 'adjustment');
    expect(rows('accounts').firstWhere((a) => a['id'] == 'spending')['starting_balance'], start);
  });

  flow('a fresh login gets the setup steps', (t) async {
    await tap(t, find.bySemanticsLabel('Settings'));
    await tap(t, find.text('Sign out'));
    await tap(t, find.text('Sign out').last);
    await t.enterText(find.byType(TextField).at(0), 'demo@demo.test');
    await t.enterText(find.byType(TextField).at(1), 'demopass1');
    await tap(t, find.text('Sign in'));
    expect(find.text('Your three accounts'), findsOneWidget);
    await demo.signInDemo();
  });

  flow('a transfer is one row, deleted and restored as one', (t) async {
    await write(t, 'metro card 200, chai 20, moved 2000 from savings to spending');
    await tap(t, find.text('Save all'));
    final spending = balance('spending'), savings = balance('savings');
    await tap(t, find.text('Savings → Spending'));
    await tap(t, find.text('Delete transfer'));
    await tap(t, find.text('Delete'));
    expect((balance('spending'), balance('savings')), (spending - 2000, savings + 2000));
    await tap(t, find.text('Undo'));
    expect((balance('spending'), balance('savings')), (spending, savings));
  });

  flow('try the demo, then leave', (t) async {
    await tap(t, find.bySemanticsLabel('Settings'));
    await tap(t, find.text('Sign out'));
    await tap(t, find.text('Sign out').last);
    await tap(t, find.text('Try the demo'));
    expect(find.text('Demo with made-up data. Nothing is saved.'), findsOneWidget);
    await write(t, 'chai 20');
    expect(find.textContaining('needs an account'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget, reason: 'the form still opens');
    appNavigatorKey.currentState!.popUntil((r) => r.isFirst);
    await settle(t);
    await tap(t, find.bySemanticsLabel('Settings'));
    expect(find.text('App lock'), findsNothing);
    expect(find.text('Delete account and data'), findsNothing);
    await tap(t, find.text('Leave the demo'));
    expect(find.text('Sign in'), findsOneWidget);
    await demo.signInDemo();
    await settle(t);
  });

  flow('delete account needs the word', (t) async {
    await tap(t, find.bySemanticsLabel('Settings'));
    await tap(t, find.text('Delete account and data'));
    await t.enterText(find.byType(TextField), 'delete');
    await settle(t);
    await tap(t, find.text('Delete everything'));
    expect(find.text('Delete everything'), findsOneWidget, reason: 'nothing happens');
    await t.enterText(find.byType(TextField), 'DELETE');
    await settle(t);
    await tap(t, find.text('Delete everything'));
    expect(find.text('Sign in'), findsOneWidget);
    await demo.signInDemo();
    await settle(t);
  });
}

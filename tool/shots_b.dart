import 'dart:async';

import 'package:finance_tracker/core/app_events.dart';
import 'package:finance_tracker/demo/demo_mode.dart';
import 'package:finance_tracker/screens/people/person_screen.dart';
import 'package:finance_tracker/screens/settings/delete_account_screen.dart';
import 'package:finance_tracker/screens/settings/privacy_screen.dart';
import 'package:finance_tracker/screens/settings/settings_screen.dart';
import 'package:finance_tracker/screens/settings/widgets_screen.dart';
import 'package:finance_tracker/services/app_lock_service.dart';
import 'package:finance_tracker/services/notification_service.dart';
import 'package:finance_tracker/services/widget_service.dart';
import 'package:finance_tracker/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shots.dart';

Future<void> push(WidgetTester t, Widget page,
    {double height = 844, double scale = 1}) async {
  await open(t, height: height, textScale: scale);
  openPage(appNavigatorKey.currentContext!, page);
  await settle(t);
  // The page transition outlasts one settle.
  await settle(t);
}

Future<void> settings(WidgetTester t,
    {double height = 1255, double scale = 1}) async {
  NotificationService.instance.billsOn.value = true;
  NotificationService.instance.budgetsOn.value = true;
  WidgetService.instance.hideAmounts.value = true;
  AppLockService.instance.enabled.value = false;
  await push(t, const SettingsScreen(), height: height, scale: scale);
  // Only after opening, or the lock screen covers the app.
  AppLockService.instance.enabled.value = true;
  await t.pump();
}

const meera = PersonScreen(personId: 'Meera', name: 'Meera');

void main() {
  initShots();
  shot('plan', (t) => tabShot(t, AppTab.plan, height: 1387));
  shot('plan-13', (t) => tabShot(t, AppTab.plan, height: 1700, scale: 1.3));
  shot('plan-empty', (t) => tabShot(t, AppTab.plan, mode: 'empty'));
  shot('plan-loading', (t) => tabShot(t, AppTab.plan, mode: 'loading'));
  shot('plan-bill', (t) async {
    await tabShot(t, AppTab.plan);
    await tap(t, find.text('Hostel mess fee'));
  });
  shot('plan-billform', (t) async {
    await tabShot(t, AppTab.plan);
    await tap(t, find.text('Hostel mess fee'));
    await tap(t, find.text('Edit'));
  });
  shot('plan-budgets', (t) async {
    await tabShot(t, AppTab.plan);
    await tap(t, find.text('Shopping'));
  });
  shot('people', (t) => tabShot(t, AppTab.people, height: 1298));
  shot('people-13', (t) => tabShot(t, AppTab.people, height: 1600, scale: 1.3));
  shot('people-empty', (t) => tabShot(t, AppTab.people, mode: 'empty'));
  shot('people-loading', (t) => tabShot(t, AppTab.people, mode: 'loading'));
  shot('people-error', (t) => tabShot(t, AppTab.people, mode: 'error'));
  shot('owe', (t) async {
    await tabShot(t, AppTab.people);
    await tap(t, find.text('I owe someone'));
  });
  shot('person', (t) => push(t, meera, height: 870));
  shot('person-13',
      (t) => push(t, const PersonScreen(personId: 'Priya', name: 'Priya'), scale: 1.3));
  shot('repayment', (t) async {
    await push(t, meera);
    await tap(t, find.text('Record repayment'));
  });
  shot('settings', settings);
  shot('settings-13', (t) => settings(t, height: 1600, scale: 1.3));
  shot('export', (t) async {
    await settings(t, height: 844);
    await tap(t, find.text('Export entries'));
  });
  shot('account', (t) async {
    await settings(t, height: 844);
    await tap(t, find.text('Spending'));
    await settle(t);
  });
  shot('account-13', (t) async {
    await settings(t, height: 844, scale: 1.3);
    await tap(t, find.text('Spending'));
    await settle(t);
  });
  shot('account-fix', (t) async {
    await settings(t, height: 844);
    await tap(t, find.text('Spending'));
    await settle(t);
    await tap(t, find.text('Balance doesn’t match your bank?'));
  });
  shot('privacy', (t) => unlocked(t, const PrivacyScreen(), height: 1150));
  shot('delete-account', (t) => unlocked(t, const DeleteAccountScreen()));
  shot('widgets', (t) => unlocked(t, const WidgetsScreen(), height: 1600));
  shot('settings-demo', (t) async {
    await open(t);
    await tryDemo(t);
    await tap(t, find.bySemanticsLabel('Settings'));
  });
  shot('demo-ask', (t) async {
    await open(t);
    await tryDemo(t);
    await tap(t, find.text('Ask'));
    await tap(t, find.text('What’s due soon?'));
  });
}

Future<void> tryDemo(WidgetTester t) async {
  unawaited(Demo.start());
  addTearDown(Demo.stop);
  await settle(t);
}

/// The settings shots leave the app lock on.
Future<void> unlocked(WidgetTester t, Widget page, {double height = 844}) {
  AppLockService.instance.enabled.value = false;
  return push(t, page, height: height);
}

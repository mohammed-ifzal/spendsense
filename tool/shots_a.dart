// Screens: Home, Insights, All activity, Entry.
import 'package:finance_tracker/core/app_events.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_main.dart' as demo;
import 'shots.dart';

Future<void> _activity(WidgetTester t, {double height = 882, double scale = 1}) async {
  await open(t, height: height, textScale: scale);
  await tap(t, find.text('See all'));
}

Future<void> _detail(WidgetTester t, String title,
    {double height = 1011, double scale = 1}) async {
  await open(t, height: 1600, textScale: scale);
  await tap(t, find.text(title));
  t.view.physicalSize = Size(390, height);
  await settle(t);
}

void main() {
  initShots();
  shot('home', (t) => tabShot(t, AppTab.home, height: 1519));
  shot('home-worked-out', (t) async {
    await open(t);
    await tap(t, find.text('See how it’s worked out'));
  });
  shot('home-empty', (t) => tabShot(t, AppTab.home, mode: 'empty'));
  shot('home-loading', (t) => tabShot(t, AppTab.home, mode: 'loading'));
  shot('home-error', (t) => tabShot(t, AppTab.home, mode: 'error'));
  shot('home-over-13', (t) async {
    await open(t, height: 1900, textScale: 1.3);
    final spending = demo.db['accounts']!.firstWhere((a) => a['id'] == 'spending');
    spending['monthly_limit'] = 5000;
    notifyTransactionsChanged();
    await settle(t);
  });
  shot('worked-13', (t) async {
    await open(t, textScale: 1.3, height: 1100);
    await tap(t, find.text('See how it’s worked out'));
  });
  shot('insights', (t) => tabShot(t, AppTab.insights, height: 1981));
  shot('insights-empty', (t) => tabShot(t, AppTab.insights, mode: 'empty'));
  shot('insights-loading', (t) => tabShot(t, AppTab.insights, mode: 'loading'));
  shot('insights-error', (t) => tabShot(t, AppTab.insights, mode: 'error'));
  shot('insights-13',
      (t) => tabShot(t, AppTab.insights, height: 2400, scale: 1.3));
  shot('activity', _activity);
  shot('activity-filter', (t) async {
    await _activity(t, height: 844);
    await tap(t, find.text('Filter'));
  });
  shot('activity-13', (t) => _activity(t, scale: 1.3));
  shot('filter-13', (t) async {
    await _activity(t, height: 1000, scale: 1.3);
    await tap(t, find.text('Filter'));
  });
  shot('activity-none', (t) async {
    await _activity(t, height: 844);
    await t.enterText(find.byType(TextField), 'zzz');
    await settle(t, 800);
  });
  shot('detail', (t) => _detail(t, 'Team dinner'));
  shot('detail-13', (t) => _detail(t, 'Team dinner', scale: 1.3, height: 1200));
  shot('detail-income', (t) => _detail(t, 'Metro card recharge', height: 844));
}

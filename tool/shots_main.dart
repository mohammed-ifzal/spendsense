import 'package:finance_tracker/services/quick_entry_service.dart';
import 'package:finance_tracker/widgets/widgets.dart';
import 'package:finance_tracker/core/app_events.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shots.dart';

Future<void> add(WidgetTester t, {double height = 844, double scale = 1}) async {
  QuickEntryService.init(appNavigatorKey);
  await open(t, height: height, textScale: scale);
  await tap(t, find.bySemanticsLabel('Add'));
}

Future<void> write(WidgetTester t, String text, {double height = 844, double scale = 1}) async {
  await add(t, height: height, scale: scale);
  await t.enterText(find.byType(TextField), text);
  await tap(t, find.text('Continue'));
}

const dinner = 'paid 500 for team dinner, split 5 ways';

Future<void> confirmOne(WidgetTester t, {double height = 844, double scale = 1}) async {
  await write(t, dinner, height: height, scale: scale);
  for (final n in ['Meera', 'Rahul', 'Aisha', 'Kabir']) {
    await tap(t, find.text(n));
  }
}

void main() {
  initShots();
  shot('confirm-one', confirmOne);
  shot('confirm-one-large', (t) => confirmOne(t, height: 1100, scale: 1.3));
  shot('confirm-many', (t) async {
    await write(t, 'metro card 200, chai 20, moved 2000 from savings to spending');
    await tap(t, find.text('Chai'));
  });
  shot('form', (t) async {
    await add(t);
    await tap(t, find.text('Use a form'));
    await t.enterText(find.byType(TextField).first, '149');
    await tap(t, find.text('Shopping'));
    await t.enterText(find.widgetWithText(AppTextField, 'Note'), 'Phone cover');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
  });
  for (final (name, scale) in [('form-split', 1.0), ('form-split-large', 1.3)]) {
    shot(name, (t) async {
      await confirmOne(t, height: 1400, scale: scale);
      await tap(t, find.text('Your share'));
      await tap(t, find.text('Split evenly'));
      await t.enterText(find.byType(TextField).at(3), '140');
      await settle(t);
    });
  }
  shot('form-split-wrong', (t) async {
    await confirmOne(t, height: 1400);
    await tap(t, find.text('Your share'));
    for (var i = 2; i < 7; i++) {
      await t.enterText(find.byType(TextField).at(i), '99.80');
    }
    await settle(t);
  });
  // Last: it leaves Add open, which blocks opening it again.
  shot('quick-entry', (t) async {
    await add(t);
    await t.enterText(find.byType(TextField), dinner);
    await settle(t);
  });
}

// The README's pictures, one phone screen each, all on the demo data:
//   flutter test --no-pub tool/shots_readme.dart --dart-define=OUT=docs/screenshots
import 'package:finance_tracker/core/app_events.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shots.dart';
import 'shots_c.dart' as c;
import 'shots_main.dart' as m;

void main() {
  initShots();
  shot('home', (t) => tabShot(t, AppTab.home));
  shot('insights', (t) => tabShot(t, AppTab.insights));
  shot('plan', (t) => tabShot(t, AppTab.plan));
  shot('people', (t) => tabShot(t, AppTab.people));
  shot('advisor', c.ask);
  shot('confirm-one', m.confirmOne);
  // Last: it leaves Add open, which blocks opening it again.
  shot('quick-entry', (t) async {
    await m.add(t);
    await t.enterText(find.byType(TextField), m.dinner);
    await settle(t);
  });
}

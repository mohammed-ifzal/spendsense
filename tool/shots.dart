// Renders real screens on the demo data to PNGs, 390dp wide like the mockups.
//   flutter test --no-pub tool/shots.dart --dart-define=OUT=build/shots --name home
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_tracker/core/app_events.dart';
import 'package:finance_tracker/main.dart';
import 'package:finance_tracker/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'demo_main.dart' as demo;

const out = String.fromEnvironment('OUT', defaultValue: 'build/shots');
const width = int.fromEnvironment('WIDTH', defaultValue: 390);
final _root = GlobalKey();

/// Lets real timers and the fake server answer, then draws.
Future<void> settle(WidgetTester t, [int ms = 350]) async {
  for (var i = 0; i < 4; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms ~/ 4)));
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> save(WidgetTester t, String name) async {
  await t.runAsync(() async {
    final box = _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 1.7);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
    image.dispose();
  });
}

/// Starts the app fresh. [height] is the window, so a tall one shows a whole
/// scrolling screen.
Future<void> open(WidgetTester t,
    {String mode = 'full', double height = 844, double textScale = 1}) async {
  demo.mode = mode;
  demo.seed();
  SupabaseService.instance.lastAccounts = const [];
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width.toDouble(), height);
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(RepaintBoundary(
      key: _root, child: FinanceTrackerApp(key: UniqueKey())));
  await settle(t);
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await settle(t);
}

/// Every shot: name, then what to do after the app opens.
void shot(String name, Future<void> Function(WidgetTester t) go) {
  testWidgets(name, (t) async {
    await http.runWithClient(() => go(t), () => demo.demoClient);
    await save(t, name);
    // Let pending snackbars and debounces finish.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}

Future<void> tabShot(WidgetTester t, AppTab tab,
    {String mode = 'full', double height = 844, double scale = 1}) async {
  await open(t, mode: mode, height: height, textScale: scale);
  currentTab.value = tab;
  await settle(t);
}

/// Call first in main(): real fonts and the demo backend.
void initShots() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(family['family'] as String);
      for (final f in family['fonts'] as List) {
        loader.addFont(rootBundle.load((f as Map)['asset'] as String));
      }
      await loader.load();
    }
    await demo.initDemo();
  });
}

void main() {
  initShots();
  shot('shell', (t) => tabShot(t, AppTab.home));
}

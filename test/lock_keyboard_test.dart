import 'dart:async';

import 'package:finance_tracker/screens/lock/app_lock_gate.dart';
import 'package:finance_tracker/services/app_lock_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the fingerprint prompt: [answer] is the finger.
late Completer<bool> answer;

void main() {
  testWidgets('a field focused behind the lock gets its keyboard on unlock',
      (t) async {
    answer = Completer();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/local_auth'), (call) async {
      return call.method == 'authenticate' ? answer.future : true;
    });
    final keyboard = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput, (call) async {
      keyboard.add(call.method);
      return null;
    });
    AppLockService.instance.enabled.value = true;
    addTearDown(() => AppLockService.instance.enabled.value = false);

    // Add, as the tile opens it: focused at once, behind the lock.
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => AppLockGate(child: child!),
      home: const Scaffold(body: TextField(autofocus: true)),
    ));
    await t.pump();
    expect(find.text('SpendSense is locked'), findsOneWidget);

    // Android ignored that first request; what counts is a new one.
    keyboard.clear();
    await t.pump(const Duration(seconds: 1));
    expect(keyboard, isNot(contains('TextInput.show')));

    answer.complete(true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('SpendSense is locked'), findsNothing);
    expect(keyboard, contains('TextInput.show'));
  });

  testWidgets('no keyboard when nothing was focused', (t) async {
    answer = Completer()..complete(true);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/local_auth'), (call) async {
      return call.method == 'authenticate' ? answer.future : true;
    });
    final keyboard = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.textInput, (call) async {
      keyboard.add(call.method);
      return null;
    });
    AppLockService.instance.enabled.value = true;
    addTearDown(() => AppLockService.instance.enabled.value = false);
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => AppLockGate(child: child!),
      home: const Scaffold(body: Text('Home')),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Home'), findsOneWidget);
    expect(keyboard, isNot(contains('TextInput.show')));
  });
}

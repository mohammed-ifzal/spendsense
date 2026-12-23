import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/format.dart';
import 'app_lock_service.dart';

/// Pushes the spending account's balance and today's spending to the Android home-screen
/// widget. The widget never loads anything itself.
class WidgetService {
  WidgetService._();
  static final WidgetService instance = WidgetService._();

  static const _hideKey = 'widget_hide_amounts';
  static const _provider = 'SpendWidgetProvider';

  /// On by default while app lock is on, until chosen by hand.
  final hideAmounts = ValueNotifier<bool>(false);
  bool? _chosen;

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _chosen = prefs.getBool(_hideKey);
    } catch (e) {
      debugPrint('[WidgetService] init error: $e');
    }
    hideAmounts.value = _chosen ?? AppLockService.instance.enabled.value;
    AppLockService.instance.enabled.addListener(_followLock);
  }

  void _followLock() {
    if (_chosen != null) return;
    hideAmounts.value = AppLockService.instance.enabled.value;
    _pushHidden();
  }

  Future<void> setHideAmounts(bool value) async {
    _chosen = hideAmounts.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_hideKey, value);
    } catch (e) {
      debugPrint('[WidgetService] setHideAmounts error: $e');
    }
    await _pushHidden();
  }

  Future<void> _pushHidden() => _push({'hidden': hideAmounts.value});

  Future<void> sync({
    required String accountName,
    required int balancePaise,
    required int spentTodayPaise,
  }) {
    final (whole, part) = splitMoney(balancePaise);
    final now = DateTime.now();
    return _push({
      'hidden': hideAmounts.value,
      'title': '$accountName balance',
      'whole': whole,
      'part': part,
      'negative': balancePaise < 0,
      'spent': '${money(spentTodayPaise)} spent today',
      // The widget shows ₹0.00 once this day is over.
      'day': '${now.year}-${now.month}-${now.day}',
    });
  }

  /// Signed out: the widget goes back to its empty state.
  Future<void> clear() => _push({
        'title': null,
        'whole': null,
        'part': null,
        'spent': null,
        'day': null,
      });

  Future<void> _push(Map<String, Object?> values) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      for (final e in values.entries) {
        switch (e.value) {
          case final bool v:
            await HomeWidget.saveWidgetData<bool>(e.key, v);
          case final v:
            await HomeWidget.saveWidgetData<String>(e.key, v as String?);
        }
      }
      await HomeWidget.updateWidget(androidName: _provider);
    } catch (e) {
      debugPrint('[WidgetService] push error: $e');
    }
  }
}

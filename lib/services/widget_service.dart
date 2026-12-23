import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_lock_service.dart';

/// The widgets in the launcher's list. [provider] is the Android class, [image]
/// its picture in assets/widgets.
enum HomeWidgetKind {
  nightWide('Night, wide', 'SpendWidgetProvider', 'night_wide'),
  nightSmall('Night, small', 'NightSmallWidget', 'night_small'),
  blushWide('Blush, wide', 'BlushWidget', 'blush_wide'),
  blushSmall('Blush, small', 'BlushSmallWidget', 'blush_small'),
  weekWide('Week, wide', 'WeekWidget', 'week_wide'),
  weekSmall('Week, small', 'WeekSmallWidget', 'week_small'),
  bar('Bar, one row', 'BarWidget', 'bar');

  const HomeWidgetKind(this.label, this.provider, this._file);
  final String label;
  final String provider;
  final String _file;

  String get image => 'assets/widgets/$_file.png';
}

/// Pushes the numbers the home-screen widgets show. A widget never loads
/// anything itself.
class WidgetService {
  WidgetService._();
  static final WidgetService instance = WidgetService._();

  static const _hideKey = 'widget_hide_amounts';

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

  /// Amounts in paise. [weekPaise] is the seven days ending today. The widget
  /// itself moves on after midnight: a new empty day, and [leftPaise] shared
  /// over the days that are left by then.
  Future<void> sync({
    required String accountName,
    required int balancePaise,
    required int leftPaise,
    required List<int> weekPaise,
  }) {
    final now = DateTime.now();
    return _push({
      'hidden': hideAmounts.value,
      'account': accountName,
      'balance': '$balancePaise',
      'left': '$leftPaise',
      'week': weekPaise.join(','),
      'day': '${now.year}-${now.month}-${now.day}',
    });
  }

  /// Signed out: the widgets go back to their empty state.
  Future<void> clear() => _push({
        'account': null,
        'balance': null,
        'left': null,
        'week': null,
        'day': null,
      });

  /// Asks the launcher to place one. False when it can't be asked.
  Future<bool> add(HomeWidgetKind kind) async {
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(androidName: kind.provider);
      return true;
    } catch (e) {
      debugPrint('[WidgetService] add error: $e');
      return false;
    }
  }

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
      for (final kind in HomeWidgetKind.values) {
        await HomeWidget.updateWidget(androidName: kind.provider);
      }
    } catch (e) {
      debugPrint('[WidgetService] push error: $e');
    }
  }
}

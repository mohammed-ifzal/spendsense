import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'supabase_service.dart';

/// Whether the four first-run steps still need to be shown.
class SetupService {
  SetupService._();

  static const _timeout = Duration(seconds: 20);

  static String? get _key {
    final uid = SupabaseService.instance.currentUserId;
    return uid == null ? null : 'setup_done_$uid';
  }

  /// Only for a ledger nobody has touched: the first step writes starting
  /// balances, so anyone with data of their own must never see it.
  static Future<bool> isNeeded() async {
    final key = _key;
    if (key == null) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(key) ?? false) return false;
      final service = SupabaseService.instance;
      final entries =
          await service.getTransactions(limit: 1).timeout(_timeout);
      var used = entries.isNotEmpty;
      if (!used) {
        final accounts = await service.getAccounts().timeout(_timeout);
        used = accounts.any((a) => a.startingBalance != 0);
      }
      if (used) await prefs.setBool(key, true);
      return !used;
    } catch (e) {
      debugPrint('[SetupService] isNeeded error: $e');
      return false;
    }
  }

  static Future<void> markDone() async {
    final key = _key;
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, true);
    } catch (e) {
      debugPrint('[SetupService] markDone error: $e');
    }
  }
}

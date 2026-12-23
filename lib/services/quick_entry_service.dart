import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_events.dart';
import '../demo/demo_mode.dart';
import '../screens/transactions/quick_entry_screen.dart';
import '../services/supabase_service.dart';
import '../widgets/page.dart';

/// Bridges the Android "Log Transaction" Quick Settings Tile to Flutter
///. The tile launches MainActivity with a special
/// action; MainActivity reports it here over a MethodChannel, and we open
/// the transaction entry popup on top of whatever is showing.
class QuickEntryService {
  QuickEntryService._();

  static const _channel = MethodChannel('finance_tracker/quick_entry');
  static GlobalKey<NavigatorState>? _navigatorKey;
  static bool _opening = false;

  static void init(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
    if (kIsWeb) return; // Browser preview: no Quick Settings Tile.

    // Tile tapped while the app was already running.
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'quickEntry') openQuickEntry();
    });

    // Tile tapped to cold-start the app: ask MainActivity whether this launch
    // came from the tile, once the first frame is up.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final pending =
            await _channel.invokeMethod<bool>('consumePendingQuickEntry');
        if (pending == true) openQuickEntry();
      } catch (e) {
        debugPrint('[QuickEntryService] consumePendingQuickEntry error: $e');
      }
    });
  }

  static Future<void> openQuickEntry() async {
    if (_opening) return;
    final navigator = _navigatorKey?.currentState;
    if (navigator == null) return;

    // Not signed in — AuthGate is already showing the login screen; the tile
    // just brings the app forward.
    if (supabase.auth.currentSession == null) return;

    _opening = true;
    try {
      var accounts = SupabaseService.instance.lastAccounts;
      if (accounts.isEmpty) {
        try {
          // Right after sign-up the three accounts may not exist yet.
          await SupabaseService.instance.ensureDefaultAccounts();
          accounts = await SupabaseService.instance.getAccounts();
        } catch (_) {
          // Reported below.
        }
      }
      if (accounts.isEmpty) {
        showMessage('Couldn’t load your accounts. Check your connection.',
            isError: true);
        return;
      }
      // The form fires transactionsChanged on save; listeners handle reloads.
      await navigator
          .push<Object?>(instantRoute(QuickEntryScreen(accounts: accounts)));
    } finally {
      _opening = false;
    }
  }

}

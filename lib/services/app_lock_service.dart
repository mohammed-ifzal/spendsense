import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App lock: optional biometric gate on app open
/// and on resume from background. The preference is LOCAL ONLY
/// (shared_preferences, never Supabase) — it guards this device's screen,
/// not the account. Device credential (PIN/pattern) is the automatic
/// fallback when biometrics fail or aren't enrolled.
class AppLockService {
  AppLockService._();
  static final AppLockService instance = AppLockService._();

  static const _prefKey = 'app_lock_enabled';

  final _auth = LocalAuthentication();

  /// Whether the lock is on — the gate and the settings toggle both listen.
  /// Read from prefs once at startup via [init].
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  bool _initialized = false;

  /// Load the stored preference. Called before runApp so the gate's first
  /// frame already knows whether to cover the app (no content flash).
  Future<void> init() async {
    if (_initialized || kIsWeb) return; // Browser preview: no app lock.
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(_prefKey) ?? false;
    } catch (e) {
      debugPrint('[AppLockService] init error: $e');
    }
  }

  Future<void> setEnabled(bool value) async {
    enabled.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, value);
    } catch (e) {
      debugPrint('[AppLockService] setEnabled error: $e');
    }
  }

  /// True when the device can authenticate at all (biometrics enrolled or
  /// a PIN/pattern set) — gates the settings toggle.
  Future<bool> isDeviceSupported() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (e) {
      debugPrint('[AppLockService] isDeviceSupported error: $e');
      return false;
    }
  }

  /// Show the system biometric prompt. Returns true on success. Never
  /// throws — a platform error just fails the unlock.
  Future<bool> authenticate({String reason = 'Unlock SpendSense'}) async {
    if (kIsWeb) return false;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          // Device PIN/pattern fallback when biometrics are unavailable.
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } catch (e) {
      debugPrint('[AppLockService] authenticate error: $e');
      return false;
    }
  }
}

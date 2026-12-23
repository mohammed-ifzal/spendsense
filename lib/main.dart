import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_events.dart';
import 'core/messages.dart';
import 'demo/demo_mode.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/auth/set_password_screen.dart';
import 'screens/lock/app_lock_gate.dart';
import 'screens/onboarding/setup_screen.dart';
import 'screens/shell/app_shell.dart';
import 'services/app_lock_service.dart';
import 'services/ledger_sync.dart';
import 'services/notification_service.dart';
import 'services/quick_entry_service.dart';
import 'services/setup_service.dart';
import 'services/supabase_service.dart';
import 'services/widget_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.base,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  await dotenv.load(fileName: '.env');

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL'] ?? '',
    publishableKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
  );

  QuickEntryService.init(appNavigatorKey);

  // Before runApp so the gate's first frame already covers the app when the
  // lock is on — no content flash.
  await AppLockService.instance.init();
  await WidgetService.instance.init();
  await NotificationService.instance.init();

  // The web version is a public demo: it opens on made-up data, with a link to
  // sign in. Anyone already signed in goes to their own data.
  if (kIsWeb && Supabase.instance.client.auth.currentSession == null) {
    await Demo.start();
  }

  runApp(const FinanceTrackerApp());
}

class FinanceTrackerApp extends StatelessWidget {
  const FinanceTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SpendSense',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      scaffoldMessengerKey: appMessengerKey,
      theme: AppTheme.darkTheme,
      // The lock gate wraps the Navigator itself, so pushed routes —
      // including the Quick Settings Tile popup — are behind it.
      builder: (context, child) => _PhoneWidth(AppLockGate(child: child!)),
      home: const AuthGate(),
    );
  }
}

/// Routes to the app shell when a session exists, AuthScreen otherwise.
/// While the demo is open it shows the app on made-up data instead.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<AuthState> _subscription;

  /// Opened from a password-reset link: ask for the new password first.
  bool _settingPassword = false;

  /// First sign-in on a fresh login: null while checking.
  bool? _needsSetup;

  @override
  void initState() {
    super.initState();
    Demo.active.addListener(_demoChanged);
    _checkSetup();
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        if (!mounted) return;
        // A real session always wins over the demo.
        if (state.session != null) Demo.stop();
        setState(() {
          if (state.event == AuthChangeEvent.passwordRecovery) {
            _settingPassword = true;
          } else if (state.event == AuthChangeEvent.signedOut) {
            _settingPassword = false;
            _needsSetup = null;
          }
        });
        if (state.event == AuthChangeEvent.signedOut) LedgerSync.stop();
        if (state.event == AuthChangeEvent.signedIn) _checkSetup();
        if (state.event == AuthChangeEvent.passwordRecovery) {
          // Reveal it if other screens are open on top.
          appNavigatorKey.currentState?.popUntil((r) => r.isFirst);
        }
      },
      onError: (Object e) {
        // An expired or already used link, or a failed session refresh.
        debugPrint('[AuthGate] auth error: $e');
        if (!mounted || e is! AuthException || e is AuthRetryableFetchException) {
          return;
        }
        showMessage(friendlyError(e), isError: true);
      },
    );
  }

  void _demoChanged() {
    SupabaseService.instance.lastAccounts = const [];
    if (mounted) setState(() {});
  }

  Future<void> _checkSetup() async {
    if (_needsSetup != null ||
        Supabase.instance.client.auth.currentSession == null) {
      return;
    }
    final needed = await SetupService.isNeeded()
        .timeout(const Duration(seconds: 8), onTimeout: () => false);
    if (mounted) setState(() => _needsSetup = needed);
  }

  Future<void> _finishSetup() async {
    await SetupService.markDone();
    if (mounted) setState(() => _needsSetup = false);
  }

  @override
  void dispose() {
    Demo.active.removeListener(_demoChanged);
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Demo.active.value) return const AppShell(key: ValueKey('demo'));
    if (Supabase.instance.client.auth.currentSession == null) {
      return const AuthScreen();
    }
    if (_settingPassword) {
      return SetPasswordScreen(
        onDone: () => setState(() => _settingPassword = false),
      );
    }
    // Existing users go straight in; only a fresh login waits for the check.
    if (_needsSetup == true) return SetupScreen(onDone: _finishSetup);
    if (_needsSetup == null) return const ColoredBox(color: AppColors.base);
    return const AppShell();
  }
}

/// The screens are drawn for a phone. In a wide browser window they keep that
/// width, in the middle.
class _PhoneWidth extends StatelessWidget {
  final Widget child;
  const _PhoneWidth(this.child);

  static const _max = 480.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (!kIsWeb || media.size.width <= _max) return child;
    return ColoredBox(
      color: AppColors.base,
      child: Center(
        child: SizedBox(
          width: _max,
          child: ClipRect(
            child: MediaQuery(
              data: media.copyWith(size: Size(_max, media.size.height)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

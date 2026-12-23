import 'package:flutter/material.dart';

import '../../services/app_lock_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

/// Full-app biometric gate. Installed via
/// MaterialApp.builder, ABOVE the Navigator — so it also covers routes
/// pushed from outside the tree, like the Quick Settings Tile popup.
///
/// Locks on cold start and on resume after more than [_graceSeconds] in the
/// background. The app content stays mounted (Offstage) so no state is lost
/// while locked — it just isn't painted.
class AppLockGate extends StatefulWidget {
  final Widget child;

  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate>
    with WidgetsBindingObserver {
  /// Short background hops (share sheet, notification peek) don't re-lock.
  static const _graceSeconds = 30;

  bool _locked = false;

  /// The biometric dialog itself pauses/resumes the activity — while it's
  /// up, lifecycle events must not re-lock or record a pause time.
  bool _authenticating = false;

  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppLockService.instance.enabled.addListener(_onEnabledChanged);
    if (AppLockService.instance.enabled.value) {
      _locked = true;
      // Prompt as soon as the first frame is up (cold-start lock).
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryUnlock());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppLockService.instance.enabled.removeListener(_onEnabledChanged);
    super.dispose();
  }

  /// Turning the lock off in settings releases a locked gate immediately
  /// (the toggle itself already required authentication).
  void _onEnabledChanged() {
    if (!AppLockService.instance.enabled.value && _locked) {
      setState(() => _locked = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authenticating) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (!AppLockService.instance.enabled.value || _locked) return;
      if (pausedAt != null &&
          DateTime.now().difference(pausedAt).inSeconds >= _graceSeconds) {
        setState(() => _locked = true);
        _tryUnlock();
      }
    }
  }

  Future<void> _tryUnlock() async {
    if (_authenticating || !_locked) return;
    _authenticating = true;
    try {
      final ok = await AppLockService.instance.authenticate();
      if (ok && mounted) {
        setState(() => _locked = false);
        _restoreKeyboard();
      }
    } finally {
      _authenticating = false;
    }
  }

  /// A field focused while locked (Add, opened by the tile) asked for the
  /// keyboard when the system prompt had the window, so Android ignored it.
  /// Ask again once the prompt is gone.
  Future<void> _restoreKeyboard() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted || _locked) return;
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>()
        ?.requestKeyboard();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Keep the app mounted but unpainted while locked — unlocking
        // returns to exactly where the user was.
        Offstage(offstage: _locked, child: widget.child),
        if (_locked) _LockScreen(onUnlock: _tryUnlock),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  final VoidCallback onUnlock;
  const _LockScreen({required this.onUnlock});

  @override
  Widget build(BuildContext context) => AppPage.bare(
        footer: PrimaryButton('Unlock',
            icon: Icons.fingerprint_rounded, onTap: onUnlock),
        children: [
          const SizedBox(height: 236),
          const Icon(Icons.lock_outline_rounded,
              size: 36, color: AppColors.accent),
          const SizedBox(height: 20),
          Semantics(
            header: true,
            child: const Text('SpendSense is locked',
                textAlign: TextAlign.center, style: AppText.title),
          ),
          const SizedBox(height: 6),
          Text('Use your fingerprint or phone PIN.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: AppColors.muted)),
        ],
      );
}

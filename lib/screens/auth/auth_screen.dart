import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/messages.dart';
import '../../demo/demo_mode.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import '../settings/privacy_screen.dart';

/// Email/password sign-in and sign-up, with client-side attempt limiting:
/// 5 failed sign-ins → 15-minute lockout.
/// Navigation on success is handled by AuthGate (auth state stream).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  /// Sign-ups are switched off on the server; flip to show the form again.
  static const signUpsOpen = false;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSignUpMode = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _emailError;
  String? _passwordError;

  // ── Login attempt limiting ─────────────────────────────────────
  int _loginAttempts = 0;
  DateTime? _lockoutUntil;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool _validate() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    setState(() {
      _emailError = email.isEmpty
          ? 'Email is required'
          : !RegExp(r'^[\w\-.]+@([\w-]+\.)+[\w-]{2,}$').hasMatch(email)
              ? 'Enter a valid email address'
              : null;
      _passwordError = password.isEmpty
          ? 'Password is required'
          : password.length < 8
              ? 'Password must be at least 8 characters'
              : null;
    });
    return _emailError == null && _passwordError == null;
  }

  Future<void> _handleSubmit() async {
    if (_isLoading || !_validate()) return;

    // ── Lockout check ────────────────────────────────────────────
    if (!_isSignUpMode &&
        _lockoutUntil != null &&
        DateTime.now().isBefore(_lockoutUntil!)) {
      final remaining = _lockoutUntil!.difference(DateTime.now());
      final minutes = remaining.inMinutes + 1;
      _showError(
          'Too many attempts. Try again in $minutes minute${minutes == 1 ? '' : 's'}.');
      return;
    }

    setState(() => _isLoading = true);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      if (_isSignUpMode) {
        await SupabaseService.instance.signUp(email: email, password: password);
      } else {
        await SupabaseService.instance.signIn(email: email, password: password);
      }
      // Success — reset attempt counter. AuthGate handles navigation.
      _loginAttempts = 0;
      _lockoutUntil = null;
    } catch (e) {
      if (!mounted) return;
      final errorStr = e.toString();
      final isInvalidCredentials = errorStr.contains('Invalid login credentials') ||
          errorStr.contains('invalid_credentials');

      // ── Count failed sign-in attempts (sign-up errors are not rate-limited) ──
      if (!_isSignUpMode && isInvalidCredentials) {
        _loginAttempts++;
        if (_loginAttempts >= 5) {
          _lockoutUntil = DateTime.now().add(const Duration(minutes: 15));
          _showError(
              'Too many failed attempts. Please wait 15 minutes or reset your password.');
        } else {
          _showError('Incorrect email or password.');
        }
      } else {
        _showError(friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleForgotPassword() async {
    if (_isLoading) return; // a second tap would hit the email rate limit
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      showMessage('Enter your email above first, then tap Forgot password.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await SupabaseService.instance.sendPasswordReset(email: email);
      showMessage('Reset link sent to $email. Open it on this ${kIsWeb ? 'device' : 'phone'}.');
    } catch (e) {
      showMessage(friendlyError(e), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _tryDemo() async {
    if (_isLoading) return;
    FocusManager.instance.primaryFocus?.unfocus();
    // AuthGate swaps this screen for the app.
    await Demo.start();
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _passwordError = message);
  }

  void _toggleMode() => setState(() {
        _isSignUpMode = !_isSignUpMode;
        _emailError = null;
        _passwordError = null;
      });

  @override
  Widget build(BuildContext context) {
    final longEnough = _passwordController.text.length >= 8;
    return AppPage.bare(
      children: [
        const SizedBox(height: 88),
        Semantics(
            header: true,
            child: const Text('SpendSense', style: AppText.brand)),
        const SizedBox(height: 4),
        Text(
          _isSignUpMode
              ? 'Create your account.'
              : 'Every rupee, accounted for.',
          style: AppText.body.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: 32),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Email',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                error: _emailError,
                onChanged: (_) {
                  if (_emailError != null) setState(() => _emailError = null);
                },
              ),
              const SizedBox(height: 20),
              AppTextField(
                label: 'Password',
                controller: _passwordController,
                obscure: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: [
                  _isSignUpMode
                      ? AutofillHints.newPassword
                      : AutofillHints.password
                ],
                error: _passwordError,
                trailing: AppIconButton(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  label:
                      _obscurePassword ? 'Show password' : 'Hide password',
                  color: AppColors.muted,
                  onTap: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                onChanged: (_) => setState(() => _passwordError = null),
                onSubmitted: (_) => _handleSubmit(),
              ),
            ],
          ),
        ),
        if (_isSignUpMode && longEnough && _passwordError == null) ...[
          const SizedBox(height: 8),
          const InlineNote('At least 8 characters', ok: true),
        ],
        if (!_isSignUpMode) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child:
                TextLink('Forgot password?', onTap: _handleForgotPassword),
          ),
        ],
        SizedBox(height: _isSignUpMode ? 24 : 12),
        PrimaryButton(_isSignUpMode ? 'Create account' : 'Sign in',
            busy: _isLoading, onTap: _handleSubmit),
        const SizedBox(height: 12),
        OutlineButton('Try the demo', onTap: _tryDemo),
        const SizedBox(height: 8),
        const Text('Made-up data, no account needed. Nothing is saved.',
            textAlign: TextAlign.center, style: AppText.small),
        if (AuthScreen.signUpsOpen) ...[
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text(
                  _isSignUpMode
                      ? 'Already have an account?'
                      : 'Don’t have an account?',
                  style: AppText.support),
              TextLink(_isSignUpMode ? 'Sign in' : 'Sign up',
                  onTap: _toggleMode),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Center(
          child: TextLink('Privacy',
              onTap: () => openPage(context, const PrivacyScreen())),
        ),
      ],
    );
  }
}

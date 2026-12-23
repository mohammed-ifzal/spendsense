import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/messages.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

/// Shown after the user opens the reset link from their email. The link has
/// already signed them in; this sets the new password. [onDone] returns to
/// the normal app.
class SetPasswordScreen extends StatefulWidget {
  final VoidCallback onDone;

  const SetPasswordScreen({super.key, required this.onDone});

  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isSaving = false;
  bool _obscure = true;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() {
      _tried = true;
      _error = null;
    });
    final password = _passwordController.text;
    if (password.length < 8 || _confirmController.text != password) return;
    setState(() => _isSaving = true);
    try {
      await SupabaseService.instance.updatePassword(password);
      if (mounted) widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// The reset link signed them in, so leaving without a new password signs
  /// out again; AuthGate then shows sign in.
  Future<void> _cancel() async {
    try {
      await SupabaseService.instance.signOut();
    } catch (e) {
      showMessage(friendlyError(e), isError: true);
    }
  }

  Widget _eye() => AppIconButton(
        _obscure
            ? Icons.visibility_outlined
            : Icons.visibility_off_outlined,
        label: _obscure ? 'Show password' : 'Hide password',
        color: AppColors.muted,
        onTap: () => setState(() => _obscure = !_obscure),
      );

  @override
  Widget build(BuildContext context) {
    final password = _passwordController.text;
    final longEnough = password.length >= 8;
    final mismatch = _tried && _confirmController.text != password;
    return AppPage(
      title: 'Set a new password',
      lead: PageLead.close,
      onLead: _cancel,
      children: [
        Text(
          'You opened the reset link, so choose a new password to carry on.',
          style: AppText.body.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: 24),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'New password',
                controller: _passwordController,
                obscure: _obscure,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                trailing: _eye(),
                error: _tried && !longEnough
                    ? 'Use at least 8 characters'
                    : null,
                onChanged: (_) => setState(() => _error = null),
              ),
              if (longEnough) ...[
                const SizedBox(height: 8),
                const InlineNote('At least 8 characters', ok: true),
              ],
              const SizedBox(height: 20),
              AppTextField(
                label: 'Repeat new password',
                controller: _confirmController,
                obscure: _obscure,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                trailing: _eye(),
                error: mismatch ? 'The passwords don’t match' : null,
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _save(),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          InlineNote(_error!),
        ],
        const SizedBox(height: 28),
        PrimaryButton('Save password', busy: _isSaving, onTap: _save),
      ],
    );
  }
}

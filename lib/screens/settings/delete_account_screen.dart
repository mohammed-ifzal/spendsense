import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../core/messages.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'export_sheet.dart';

/// Deletes the login and everything stored under it, once DELETE is typed.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  static const word = 'DELETE';

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _typed = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _confirmed => _typed.text.trim() == DeleteAccountScreen.word;

  Future<void> _delete() async {
    if (_busy || !_confirmed) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await SupabaseService.instance.deleteAccount();
      navigator.popUntil((route) => route.isFirst);
      showMessage('Your account and data are deleted.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Couldn’t finish deleting: ${friendlyError(e)} Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AppPage(
          title: 'Delete account',
          footer: PrimaryButton('Delete everything',
              busy: _busy, onTap: _confirmed ? _delete : null),
          children: [
            const SizedBox(height: 8),
            Text(
              'This removes your login, accounts, entries, people, bills and '
              'budgets. It can’t be undone.',
              style: AppText.body.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextLink('Export your entries first',
                  onTap: _busy ? null : () => showExportSheet(context)),
            ),
            const SizedBox(height: 20),
            AppTextField(
              label: 'Type ${DeleteAccountScreen.word} to confirm',
              controller: _typed,
              capitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _delete(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              InlineNote(_error!),
            ],
          ],
        ),
      );
}

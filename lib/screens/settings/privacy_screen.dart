import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

/// What is stored, who can see it and how to delete it. Keep this in step with
/// what the app really does.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _parts = [
    (
      'What’s stored',
      'Your email address, and what you enter: accounts and balances, entries, '
          'bills, budgets, and the names you type under People. It’s kept in a '
          'Supabase database. SpendSense never connects to your bank and '
          'doesn’t read your messages.',
    ),
    (
      'Who can see it',
      'The app only shows your data to you: the database checks who is asking '
          'on every request. The person who runs this SpendSense project has '
          'admin access to the database and could technically read it. There '
          'are no ads and no tracking, and nothing is sold.',
    ),
    (
      'What goes to Claude',
      'A sentence you type in Add, a question in Ask, or a request for a month '
          'in words is sent to Anthropic’s Claude to be answered, along with '
          'your account names and categories. Ask and the month summary also '
          'send the balances, entries and names needed for the answer. If you '
          'only use the form, nothing is sent.',
    ),
    (
      'What stays on your device',
      'App lock, reminder and widget settings, and your sign-in.',
    ),
    (
      'How to delete it',
      'Settings, then Delete account and data. It removes your login and every '
          'row you’ve stored, straight away. Database backups kept by Supabase, '
          'if any, expire on their own schedule.',
    ),
  ];

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'Privacy',
        children: [
          for (final (i, (title, text)) in _parts.indexed)
            Section(
              title: title,
              top: i == 0 ? 8 : AppSpace.section,
              child: Text(text,
                  style: AppText.body.copyWith(color: AppColors.muted)),
            ),
        ],
      );
}

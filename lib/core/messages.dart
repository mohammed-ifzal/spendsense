import 'package:supabase_flutter/supabase_flutter.dart';

/// Readable text for an error from a save. Messages raised by the database
/// functions (migration 008, code P0001) are written for the user.
String friendlyError(Object e) {
  if (e is PostgrestException) {
    return e.code == 'P0001' ? e.message : 'the server rejected it (${e.code}).';
  }
  if (e is FunctionException) return 'the server didn’t answer.';
  if (e is AuthException) {
    return switch (e.code) {
      'over_email_send_rate_limit' =>
        'An email was just sent. Wait a minute before asking for another.',
      'user_already_exists' =>
        'This email already has an account. Sign in, or reset the password.',
      'same_password' => 'That is already your password. Choose a new one.',
      'otp_expired' || 'access_denied' =>
        'That link has expired or was already used. Ask for a new one.',
      _ => e.message,
    };
  }
  final text = e.toString();
  if (text.contains('SocketException') || text.contains('ClientException')) {
    return 'no connection.';
  }
  return text.replaceAll('Exception:', '').trim();
}

/// What else changes when a transaction is deleted.
String deleteWarning({required bool isSplit, required bool isRepayment}) {
  if (isRepayment) {
    return 'This undoes the repayment: the amount becomes owed again.';
  }
  if (isSplit) {
    return 'What people owe you for this bill is removed too. Repayments '
        'already recorded stay, and may show as money you owe them.';
  }
  return 'This removes it from your balance.';
}

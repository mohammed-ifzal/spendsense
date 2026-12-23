// F5: the same 12 sentences through the deployed proxy on two parser models.
// Uses the app's own signed-in session, saves nothing.
//   flutter run -d <phone> -t tool/model_eval.dart     (results in the log)
import 'package:finance_tracker/models/parsed_transaction.dart';
import 'package:finance_tracker/services/ai_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const candidate = 'claude-haiku-5-5';

/// Sentence -> what a right answer looks like, in [describe]'s format.
const cases = {
  'paid 500 for dinner, split 5 ways, my share 100':
      'debit 500 spending food split own 100 of 5',
  'rahul paid 900 for the movie, i owe him 300': '(none)',
  'metro card 200, chai 20': 'debit 200 spending transport | debit 20 spending food',
  'moved 2000 from savings to spending':
      'debit 2000 savings transfer | credit 2000 spending transfer',
  'bought some stuff': '(none, or one with no amount and low confidence)',
  'chai 20 diya': 'debit 20 spending food',
  'rahul ko 200 bheje': 'debit 200 spending other, never transfer',
  'got 11000 from home': 'credit 11000 income',
  'kitaab ke liye 350 diye': 'debit 350 spending education',
  'adobe subscription 1915 yesterday': 'debit 1915 spending subscriptions, dated yesterday',
  'lunch 360 split with meera': 'debit 360 spending food split own 180 of 2',
  'recharge 349 and auto 80 and groceries 1180.50':
      'debit 349 spending bills | debit 80 spending transport | debit 1180.5 spending food',
};

String describe(List<ParsedTransaction>? r) => r == null
    ? 'FAILED'
    : r.isEmpty
        ? '(none)'
        : r
            .map((p) => [
                  p.direction.name,
                  p.amount ?? 'no amount',
                  p.accountName ?? 'no account',
                  p.category ?? 'no category',
                  if (p.isSplit) 'split own ${p.ownShare} of ${p.splitCount}',
                  if (p.occurredOn != null)
                    p.occurredOn!.toIso8601String().split('T').first,
                  '[${p.note}, ${p.confidence}]',
                ].join(' '))
            .join(' | ');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL'] ?? '',
    publishableKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
  );
  runApp(const ColoredBox(color: Colors.black));
  if (Supabase.instance.client.auth.currentSession == null) {
    debugPrint('EVAL not signed in');
    return;
  }
  for (final e in cases.entries) {
    debugPrint('EVAL > ${e.key}\nEVAL   want: ${e.value}');
    for (final model in [AIService.parserModel, candidate]) {
      final watch = Stopwatch()..start();
      final r = await AIService.instance.parseTransactions(e.key, model: model);
      debugPrint('EVAL   $model ${watch.elapsedMilliseconds}ms: ${describe(r)}');
    }
  }
  debugPrint('EVAL done');
}

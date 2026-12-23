import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../core/constants.dart';
import '../core/money.dart';
import '../demo/demo_mode.dart';
import '../models/account.dart';
import '../models/parsed_transaction.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import 'supabase_service.dart';

/// Why Claude can't answer right now, in words for the user. Everything else
/// that goes wrong is just "no result".
class AiUnavailable implements Exception {
  final String message;
  const AiUnavailable(this.message);

  @override
  String toString() => message;
}

/// All Claude calls. They go through the Supabase Edge Function claude-proxy;
/// the API key never lives in this app.
class AIService {
  AIService._();
  static final AIService instance = AIService._();

  /// Parser model. Small structured-output task, so Haiku by default —
  /// bump to 'claude-opus-4-8' here if parse quality is ever poor.
  static const parserModel = 'claude-haiku-4-5';

  /// Month-summary model. Haiku by default, same
  /// reasoning as the parser — bump to 'claude-opus-4-8' here for richer
  /// prose if quality is ever underwhelming.
  static const summaryModel = 'claude-haiku-4-5';

  /// Advisor chat model: stronger than the parser —
  /// it reasons over the user's real money. Bump to 'claude-opus-4-8' here
  /// for deeper reasoning.
  static const chatModel = 'claude-sonnet-5-6';

  static const _demoParse =
      'Reading sentences is off in the demo. The form works.';
  static const _demoAsk =
      'Ask is off in the demo. In the full app it answers from your own entries.';
  static const _demoMonth = 'Month summaries are off in the demo.';
  static const _off =
      'AI features are off for this account. Everything else works, including the form.';
  static const _limitParse =
      'That’s all the sentences for today. The form still works, and this resets at midnight.';
  static const _limitAsk =
      'That’s all the questions for today. Ask is back after midnight.';

  /// Hard cap on tool round-trips per user message; on the last round the
  /// request goes out with tool_choice none so Claude must answer.
  static const _maxToolRounds = 6;

  static String get _proxyUrl =>
      '${dotenv.env['SUPABASE_URL']}/functions/v1/claude-proxy';

  /// Structured-output schema — contract v2:
  /// an ARRAY of transaction objects, one per money movement, with
  /// bank-true amounts. The API guarantees the response validates.
  /// [accounts] are the keys this user has.
  static Map<String, Object> _parseSchema(List<String> accounts) => {
    'type': 'object',
    'properties': {
      'transactions': {
        'type': 'array',
        'description':
            'One object per real money movement. Empty if the text describes none.',
        'items': {
          'type': 'object',
          'properties': {
            'amount': {
              'type': ['number', 'null'],
              'description':
                  'The REAL money that moved in INR — matches the bank statement. For a shared bill the user paid, this is the FULL bill. Null if no clear amount was stated.',
            },
            'direction': {
              'type': 'string',
              'enum': ['debit', 'credit'],
              'description': 'debit = money out, credit = money in.',
            },
            'account': {
              'anyOf': [
                {'type': 'string', 'enum': accounts},
                {'type': 'null'},
              ],
              'description':
                  'Best guess of the account, or null when genuinely ambiguous.',
            },
            'category': {
              'type': ['string', 'null'],
              'description':
                  'Lowercase category. Prefer one of the suggested categories when it fits; otherwise a short free-text category; null if unclear.',
            },
            'note': {
              'type': ['string', 'null'],
              'description': 'Short human-readable note, or null.',
            },
            'is_split': {'type': 'boolean'},
            'own_share': {
              'type': ['number', 'null'],
              'description':
                  "The user's own personal share in INR when is_split, else null.",
            },
            'split_count': {
              'type': ['integer', 'null'],
              'description': 'Number of ways split when is_split, else null.',
            },
            'occurred_on': {
              'type': ['string', 'null'],
              'description':
                  'YYYY-MM-DD, only when the text names a day (e.g. "yesterday", "on the 3rd"). Null means today.',
            },
            'confidence': {
              'type': 'string',
              'enum': ['high', 'medium', 'low'],
              'description':
                  'low = this may not be a transaction at all, or key facts are guesses.',
            },
          },
          'required': [
            'amount',
            'direction',
            'account',
            'category',
            'note',
            'is_split',
            'own_share',
            'split_count',
            'occurred_on',
            'confidence',
          ],
          'additionalProperties': false,
        },
      },
    },
    'required': ['transactions'],
    'additionalProperties': false,
  };

  String _systemPrompt(List<Account> accounts, List<String> used) {
    final today = DateFormat('yyyy-MM-dd (EEEE)').format(DateTime.now());
    final from = accounts.spending ?? accounts.first;
    final to = accounts.firstWhere((a) => a.id != from.id, orElse: () => from);
    final lines = [
      for (final a in accounts)
        '- ${a.name}: "${a.displayName}"${kAccountRoles[a.name] == null ? '' : ' (${kAccountRoles[a.name]})'}',
    ].join('\n');
    final categories = {
      ...kCategories,
      ...used.map((c) => c.trim().toLowerCase()),
    }..removeAll(const ['adjustment', 'repayment']);
    return '''
You convert a casual, natural-language description of personal financial activity (Indian context, amounts in INR/₹) into structured JSON: an array with ONE object per real money movement.

Today is $today.

The user's accounts, as key: "the name they use" (purpose). Answer with the key:
$lines

Suggested categories: ${categories.join(', ')}.

Rules:
- One object per money movement. "moved 2000 from ${from.displayName} to ${to.displayName}" is TWO entries: a 2000 debit from ${from.name} and a 2000 credit to ${to.name}, both category "transfer".
- "transfer" is ONLY for moves between the user's own accounts. Money sent to or received from another person ("rahul ko 200 bheje", "sent mum 500") is ONE entry: use the category of what it was for, or "other" when that isn't said, and name the person in the note.
- "amount" is ALWAYS the real money that moved — what the bank statement shows. For "paid 500 for dinner, split 5 ways, my share was 100": amount 500, is_split true, own_share 100, split_count 5.
- If a split is mentioned without an explicit share, compute own_share = amount / split_count.
- If someone ELSE paid a shared bill and the user merely owes their share, NO money moved from the user's accounts — emit no entry for it.
- If no clear amount is stated, use null — never invent one.
- "account": the one the text names, otherwise the one whose name or purpose fits best. Food, travel and other everyday payments → ${from.name}. Use null when genuinely ambiguous.
- "occurred_on" only when the text names a day; otherwise null (= today).
- "confidence" (per entry): high when amount + direction are explicit; medium when you inferred something important; low when this may not describe a transaction.
- If the text describes no money movement at all, return an empty array.''';
  }

  /// Parse a natural-language entry into one or more transactions
  ///. Returns null on any failure — the UI falls back
  /// to the blank form with the raw text preserved. An empty
  /// list is a valid result: the text described no money movement.
  Future<List<ParsedTransaction>?> parseTransactions(String text,
      {String model = parserModel}) async {
    try {
      if (Demo.active.value) throw const AiUnavailable(_demoParse);
      final (accounts, used) = await _parserContext();
      final data = await _postMessages({
        'model': model,
        // Multi-entry sentences can produce several objects.
        'max_tokens': 2048,
        'system': _systemPrompt(accounts, used),
        'messages': [
          {'role': 'user', 'content': text}
        ],
        'output_config': {
          'format': {
            'type': 'json_schema',
            'schema': _parseSchema([for (final a in accounts) a.name]),
          },
        },
      }, timeout: const Duration(seconds: 30));
      if (data == null) return null;
      if (data['stop_reason'] == 'refusal') {
        debugPrint('[AIService] parse refused');
        return null;
      }
      final blocks = data['content'] as List?;
      final textBlock = blocks?.cast<Map<String, dynamic>>().firstWhere(
            (b) => b['type'] == 'text',
            orElse: () => const {},
          );
      final jsonText = textBlock?['text'] as String?;
      if (jsonText == null) return null;

      final parsed = jsonDecode(jsonText) as Map<String, dynamic>;
      return ((parsed['transactions'] as List?) ?? [])
          .cast<Map<String, dynamic>>()
          .map(ParsedTransaction.fromJson)
          .toList();
    } on AiUnavailable {
      rethrow;
    } catch (e) {
      debugPrint('[AIService] parseTransactions error: $e');
      return null;
    }
  }

  /// This user's accounts, and the categories they already use. Without a
  /// connection the starting set still gives a usable prompt.
  Future<(List<Account>, List<String>)> _parserContext() async {
    final svc = SupabaseService.instance;
    var accounts = svc.lastAccounts;
    var used = const <String>[];
    try {
      if (accounts.isEmpty) accounts = await svc.getAccounts();
      used = await svc
          .getDistinctCategories()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // The suggestions alone will do.
    }
    if (accounts.isEmpty) {
      accounts = [
        for (final a in kDefaultAccounts)
          Account(
              id: a.name, userId: '', name: a.name, displayName: a.displayName),
      ];
    }
    return (accounts, used);
  }

  /// "Explain my month". Sends a computed summary
  /// of the month's transactions — never raw notification/merchant text —
  /// and returns Claude's plain-language readout, or null on failure.
  Future<String?> summarizeMonth({
    required DateTime month,
    required List<Transaction> transactions,
    required List<Account> accounts,
  }) async {
    if (transactions.isEmpty) return null;
    if (Demo.active.value) throw const AiUnavailable(_demoMonth);
    try {
      final accountNames = {for (final a in accounts) a.id: a.displayName};

      double totalIn = 0, totalOut = 0;
      final byCategory = <String, double>{};
      final byAccount = <String, double>{};
      for (final t in transactions) {
        if (!t.isSpendOrIncome) {
          // Only in the per-account flow below.
        } else if (t.isCredit) {
          totalIn += t.amount;
        } else {
          totalOut += t.amount;
          // Personal spend: for split bills count only the
          // user's own share, not money fronted for others.
          final personal = t.isSplit ? (t.ownShare ?? t.amount) : t.amount;
          final cat = t.category ?? 'uncategorised';
          byCategory[cat] = (byCategory[cat] ?? 0) + personal;
        }
        final acc = accountNames[t.accountId] ?? 'unknown';
        byAccount[acc] = (byAccount[acc] ?? 0) +
            (t.isCredit ? t.amount : -t.amount);
      }

      final categoryLines = byCategory.entries
          .map((e) => '  ${e.key}: ₹${e.value.toStringAsFixed(0)}')
          .join('\n');
      final accountLines = byAccount.entries
          .map((e) => '  ${e.key}: net ₹${e.value.toStringAsFixed(0)}')
          .join('\n');

      final summaryInput = '''
Month: ${DateFormat('MMMM yyyy').format(month)}
Total in: ₹${totalIn.toStringAsFixed(0)}
Total out: ₹${totalOut.toStringAsFixed(0)}
Transaction count: ${transactions.length}

Personal spend by category (split bills counted at the user's own share only):
$categoryLines

Net cash flow by account (real money moved, including transfers and balance corrections):
$accountLines''';

      final data = await _postMessages({
              'model': summaryModel,
              'max_tokens': 512,
              'system':
                  'You write a short, plain-language summary of a personal finance month for the account owner. '
                  '3-5 sentences of plain prose only — no markdown, no headings, no bullet points, no title. '
                  'Warm but factual, no financial-advice boilerplate, INR amounts with ₹. '
                  'Call out anything notable: a category that dominated spend, an account that went negative or over budget, an unusually large single expense.',
              'messages': [
                {'role': 'user', 'content': summaryInput}
              ],
      }, timeout: const Duration(seconds: 30));
      if (data == null) return null;
      if (data['stop_reason'] == 'refusal') return null;
      final blocks = data['content'] as List?;
      final textBlock = blocks?.cast<Map<String, dynamic>>().firstWhere(
            (b) => b['type'] == 'text',
            orElse: () => const {},
          );
      return textBlock?['text'] as String?;
    } on AiUnavailable {
      rethrow;
    } catch (e) {
      debugPrint('[AIService] summarizeMonth error: $e');
      return null;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  //  ADVISOR CHATBOT
  // ═══════════════════════════════════════════════════════════════
  //
  // Security model: every tool below executes locally through
  // SupabaseService — the same authenticated client the whole app uses, so
  // Postgres Row Level Security (user_id = auth.uid()) scopes every row
  // SERVER-SIDE. Client-side input validation here is hygiene, not the
  // security boundary; a crafted input can at worst return the user's own
  // rows. The claude-proxy never touches the database. All tools are
  // read-only by construction — no write path exists.

  /// Read-only tool contract sent with every advisor request.
  static List<Map<String, Object>> _advisorTools(List<String> accounts) => [
    {
      'name': 'get_balances',
      'description':
          'Current balance per account (starting balance + all ledger transactions — bank-true), each account\'s role, optional monthly spending limit, and this calendar month\'s total real outflow.',
      'input_schema': {
        'type': 'object',
        'properties': <String, Object>{},
        'additionalProperties': false,
      },
    },
    {
      'name': 'get_transactions',
      'description':
          'Ledger rows, newest first. All filters optional and combinable. Amounts are the real money that moved; split rows also carry own_share (the user\'s personal portion).',
      'input_schema': {
        'type': 'object',
        'properties': {
          'from': {'type': 'string', 'description': 'YYYY-MM-DD, inclusive'},
          'to': {'type': 'string', 'description': 'YYYY-MM-DD, inclusive'},
          'account': {'type': 'string', 'enum': accounts},
          'category': {'type': 'string', 'description': 'lowercase category'},
          'direction': {
            'type': 'string',
            'enum': ['debit', 'credit'],
          },
          'limit': {
            'type': 'integer',
            'minimum': 1,
            'maximum': 100,
            'description': 'max rows, default 30',
          },
        },
        'additionalProperties': false,
      },
    },
    {
      'name': 'get_spend_summary',
      'description':
          'One month\'s totals: real money in/out (without transfers between own accounts and balance corrections), plus personal spend grouped by category and by account (split bills counted at the user\'s own share).',
      'input_schema': {
        'type': 'object',
        'properties': {
          'month': {
            'type': 'string',
            'description': 'YYYY-MM',
            'pattern': r'^\d{4}-\d{2}$',
          },
        },
        'required': ['month'],
        'additionalProperties': false,
      },
    },
    {
      'name': 'get_settlements',
      'description':
          'Unsettled split positions per person. Positive net = they owe the user; negative = the user owes them. This money is NOT in any account balance until repaid.',
      'input_schema': {
        'type': 'object',
        'properties': <String, Object>{},
        'additionalProperties': false,
      },
    },
    {
      'name': 'get_budgets',
      'description':
          'Category budgets: monthly target, this month\'s personal spend against it (own share for splits), and percent used.',
      'input_schema': {
        'type': 'object',
        'properties': <String, Object>{},
        'additionalProperties': false,
      },
    },
    {
      'name': 'get_recurring',
      'description':
          'Active recurring payments: name, expected amount, cadence, category, next due date, and days until due (negative = overdue).',
      'input_schema': {
        'type': 'object',
        'properties': <String, Object>{},
        'additionalProperties': false,
      },
    },
  ];

  /// Builds the advisor system prompt with the standing-context snapshot
  ///: account roles + balances, budget progress, recurring due
  /// soon, settle-up position, and a two-month trend — so the advisor can
  /// reason proactively without a tool call. Rebuilt every time the chat
  /// screen opens; tools stay the source of truth for anything stale.
  Future<String?> buildAdvisorSystemPrompt() async {
    try {
      final svc = SupabaseService.instance;
      final accounts = await svc.getAccounts();
      if (accounts.isEmpty) return null;
      accounts.sort((a, b) =>
          accountSortIndex(a.name).compareTo(accountSortIndex(b.name)));
      final balances = await svc.getAccountBalances();
      final monthlyDebits = await svc.getMonthlyDebitTotals();
      final budgets = await svc.getCategoryBudgets();
      final recurring = await svc.getRecurringPayments();
      final settlements = await svc.getSettlements();
      final now = DateTime.now();
      final thisMonth = await svc.getTransactionsForMonth(now);
      final lastMonth = await svc
          .getTransactionsForMonth(DateTime(now.year, now.month - 1, 1));

      String rupees(int paise) => '₹${textFromPaise(paise)}';

      // ── Accounts + net (all math in integer paise) ─────────────
      var netPaise = 0;
      final accountLines = <String>[];
      for (final a in accounts) {
        final balancePaise =
            paiseFromDouble(balances[a.id] ?? a.startingBalance);
        netPaise += balancePaise;
        final spentPaise = paiseFromDouble(monthlyDebits[a.id] ?? 0);
        String limitPart;
        final limit = a.monthlyLimit;
        if (limit != null) {
          final limitPaise = paiseFromDouble(limit);
          final pct =
              limitPaise > 0 ? (spentPaise * 100 ~/ limitPaise) : 0;
          limitPart =
              ' This month\'s outflow: ${rupees(spentPaise)} of ${rupees(limitPaise)} limit ($pct%).';
        } else {
          limitPart =
              ' This month\'s outflow: ${rupees(spentPaise)}, no monthly limit set.';
        }
        accountLines.add(
            '- ${a.displayName}${kAccountRoles[a.name] == null ? '' : ' (role: ${kAccountRoles[a.name]})'}: ${rupees(balancePaise)}.$limitPart');
      }

      // ── Budgets (personal spend = own_share for splits) ────────
      final spendByCategory = <String, int>{};
      for (final t in thisMonth) {
        if (t.isCredit || !t.isSpendOrIncome) continue;
        final personal =
            t.isSplit ? (t.ownShare ?? t.amount) : t.amount;
        final cat = t.category ?? 'uncategorised';
        spendByCategory[cat] =
            (spendByCategory[cat] ?? 0) + paiseFromDouble(personal);
      }
      final budgetLines = budgets.map((b) {
        final targetPaise = paiseFromDouble(b.monthlyAmount);
        final spentPaise = spendByCategory[b.category] ?? 0;
        final pct = targetPaise > 0 ? (spentPaise * 100 ~/ targetPaise) : 0;
        return '- ${b.category}: ${rupees(spentPaise)} of ${rupees(targetPaise)} ($pct%)';
      }).toList();

      // ── Recurring due within 14 days (incl. overdue) ───────────
      final dueLines = recurring
          .where((r) => r.daysUntilDue() <= 14)
          .map((r) {
        final days = r.daysUntilDue();
        final when = days < 0
            ? 'overdue by ${-days}d'
            : days == 0
                ? 'due today'
                : 'due in ${days}d';
        final date =
            '${r.nextDue.year}-${r.nextDue.month.toString().padLeft(2, '0')}-${r.nextDue.day.toString().padLeft(2, '0')}';
        return '- ${r.name} — ${rupees(paiseFromDouble(r.amount))} ${r.cadence.name}, $date ($when)';
      }).toList();

      // ── Settle-up net position ─────────────────────────────────
      var owedToMe = 0, iOwe = 0;
      for (final s in settlements) {
        if (s.netPaise > 0) owedToMe += s.netPaise;
        if (s.netPaise < 0) iOwe += -s.netPaise;
      }
      final settleLine = (owedToMe == 0 && iOwe == 0)
          ? 'all square'
          : 'others owe the user ${rupees(owedToMe)}; the user owes ${rupees(iOwe)}';

      // ── Two-month trend ────────────────────────────────────────
      String trendFor(List<Transaction> txs) {
        var inP = 0, outP = 0, personalP = 0;
        for (final t in txs.where((t) => t.isSpendOrIncome)) {
          final p = paiseFromDouble(t.amount);
          if (t.isCredit) {
            inP += p;
          } else {
            outP += p;
            personalP += paiseFromDouble(
                t.isSplit ? (t.ownShare ?? t.amount) : t.amount);
          }
        }
        return 'in ${rupees(inP)}, out ${rupees(outP)}, personal spend ${rupees(personalP)}';
      }

      final timestamp = DateFormat('yyyy-MM-dd HH:mm (EEEE)').format(now);
      return '''
You are the money advisor inside SpendSense, the user's personal finance tracker (Indian context; amounts in INR, written like ₹1,234).

## Snapshot — generated $timestamp. May be minutes stale; tool results always win over this snapshot when they conflict.

Accounts (balance = starting balance + full ledger, matches the bank):
${accountLines.join('\n')}
Net across all accounts: ${rupees(netPaise)}.

Category budgets (personal spend this month vs target — split bills counted at the user's OWN SHARE only):
${budgetLines.isEmpty ? 'None set.' : budgetLines.join('\n')}

Recurring payments due in the next 14 days:
${dueLines.isEmpty ? 'None due in the next 14 days.' : dueLines.join('\n')}

Settle-up: $settleLine.

Trend: this month so far — ${trendFor(thisMonth)}. Last month — ${trendFor(lastMonth)}.

## How to work

- Use the snapshot to answer directly, and volunteer a flag only when it's genuinely material — a budget at 90% or blown, an overdue or imminently-due bill, an account over or within about 10% of its monthly limit — and only when it fits the conversation. One short flag at most; never open every reply with a warning. You're a coach, not a nag.
- For anything the snapshot doesn't cover (specific transactions, other months, per-person detail), call a tool first. Never guess or invent a number. If a tool result disagrees with the snapshot, trust the tool.
- Two spend concepts — don't mix them. Balances and monthly-limit warnings use the REAL money that moved (bank-true). "Personal spend" and category budgets count only the user's own share of split bills. Transfers between the user's own accounts and balance corrections are neither spending nor income; transfers do count toward an account's monthly limit. Say which you're using when the difference matters.
- Money owed from splits is not in any account balance until actually repaid.
- Give a clear recommendation with the numbers behind it. The user asked because they want a call, not "consult a financial advisor" boilerplate. Direct, warm, brief. Plain prose — no headings or bullet lists.
- You can only read. If asked to add or change anything, say you can't and point to where in the app they can.''';
    } catch (e) {
      debugPrint('[AIService] buildAdvisorSystemPrompt error: $e');
      return null;
    }
  }

  /// One advisor turn: sends the full [messages] history (Anthropic
  /// Messages format, ending with the new user message), runs the local
  /// tool-use loop until Claude answers in text, and returns the reply plus
  /// the updated history to carry into the next turn. Null = transport
  /// failure (the caller should let the user retry).
  Future<AdvisorReply?> chat({
    required String systemPrompt,
    required List<Map<String, dynamic>> messages,
  }) async {
    if (Demo.active.value) throw const AiUnavailable(_demoAsk);
    try {
      final (accounts, _) = await _parserContext();
      final tools = _advisorTools([for (final a in accounts) a.name]);
      final working = List<Map<String, dynamic>>.from(messages);
      for (var round = 0; round <= _maxToolRounds; round++) {
        final lastRound = round == _maxToolRounds;
        final data = await _postMessages({
          'model': chatModel,
          'max_tokens': 1024,
          'system': systemPrompt,
          'messages': working,
          'tools': tools,
          // Tool budget exhausted — force a text answer.
          if (lastRound) 'tool_choice': {'type': 'none'},
        });
        if (data == null) return null;
        if (data['stop_reason'] == 'refusal') {
          working.add({
            'role': 'assistant',
            'content': [
              {'type': 'text', 'text': 'I can\'t help with that one.'}
            ],
          });
          return AdvisorReply(
              text: 'I can\'t help with that one.', history: working);
        }

        var content =
            ((data['content'] as List?) ?? []).cast<Map<String, dynamic>>();
        // A reply cut off mid tool call has no result to pair with it, and an
        // unpaired tool_use would make every later request fail.
        if (data['stop_reason'] != 'tool_use') {
          content = content.where((b) => b['type'] != 'tool_use').toList();
        }
        if (content.isEmpty) {
          content = [
            {'type': 'text', 'text': 'I ran out of room. Try a narrower question.'}
          ];
        }
        working.add({'role': 'assistant', 'content': content});

        if (data['stop_reason'] == 'tool_use' && !lastRound) {
          final results = <Map<String, dynamic>>[];
          for (final block
              in content.where((b) => b['type'] == 'tool_use')) {
            final result = await _executeTool(
              block['name'] as String,
              (block['input'] as Map?)?.cast<String, dynamic>() ?? {},
            );
            results.add({
              'type': 'tool_result',
              'tool_use_id': block['id'],
              'content': jsonEncode(result),
            });
          }
          working.add({'role': 'user', 'content': results});
          continue;
        }

        final text = content
            .where((b) => b['type'] == 'text')
            .map((b) => b['text'] as String)
            .join();
        return AdvisorReply(text: text, history: working);
      }
      return null; // unreachable — lastRound always returns
    } on AiUnavailable {
      rethrow;
    } catch (e) {
      debugPrint('[AIService] chat error: $e');
      return null;
    }
  }

  /// POST to the claude-proxy; null on any transport/API failure.
  /// [AiUnavailable] when AI is off for this login or today's requests are
  /// used up.
  Future<Map<String, dynamic>?> _postMessages(Map<String, dynamic> body,
      {Duration timeout = const Duration(seconds: 60)}) async {
    // The proxy only serves signed-in users.
    final token = supabase.auth.currentSession?.accessToken;
    if (token == null) return null;
    final response = await http
        .post(
          Uri.parse(_proxyUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);
    if (response.statusCode == 403 && response.body.contains('"ai_off"')) {
      throw const AiUnavailable(_off);
    }
    if (response.statusCode == 429 &&
        response.body.contains('"daily_limit"')) {
      throw AiUnavailable(
          response.body.contains('"parse"') ? _limitParse : _limitAsk);
    }
    if (response.statusCode != 200) {
      debugPrint(
          '[AIService] proxy error ${response.statusCode}: ${response.body}');
      return null;
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Executes one advisor tool locally. Any failure or bad input becomes an
  /// {'error': ...} result for Claude to react to — never an exception up.
  Future<Object> _executeTool(String name, Map<String, dynamic> input) async {
    try {
      switch (name) {
        case 'get_balances':
          return await _toolGetBalances();
        case 'get_transactions':
          return await _toolGetTransactions(input);
        case 'get_spend_summary':
          return await _toolGetSpendSummary(input);
        case 'get_settlements':
          return await _toolGetSettlements();
        case 'get_budgets':
          return await _toolGetBudgets();
        case 'get_recurring':
          return await _toolGetRecurring();
        default:
          return {'error': 'unknown tool: $name'};
      }
    } catch (e) {
      debugPrint('[AIService] tool $name error: $e');
      return {'error': 'tool failed: $e'};
    }
  }

  Future<Object> _toolGetBalances() async {
    final svc = SupabaseService.instance;
    final accounts = await svc.getAccounts();
    accounts.sort(
        (a, b) => accountSortIndex(a.name).compareTo(accountSortIndex(b.name)));
    final balances = await svc.getAccountBalances();
    final debits = await svc.getMonthlyDebitTotals();
    return [
      for (final a in accounts)
        {
          'name': a.name,
          'display_name': a.displayName,
          'role': kAccountRoles[a.name],
          'balance': balances[a.id] ?? a.startingBalance,
          'monthly_limit': a.monthlyLimit,
          'this_month_outflow': debits[a.id] ?? 0,
        }
    ];
  }

  Future<Object> _toolGetTransactions(Map<String, dynamic> input) async {
    final svc = SupabaseService.instance;
    DateTime? from, to;
    final fromRaw = input['from'] as String?;
    final toRaw = input['to'] as String?;
    if (fromRaw != null) {
      from = DateTime.tryParse(fromRaw);
      if (from == null) return {'error': 'invalid "from" — use YYYY-MM-DD'};
    }
    if (toRaw != null) {
      to = DateTime.tryParse(toRaw);
      if (to == null) return {'error': 'invalid "to" — use YYYY-MM-DD'};
    }
    String? accountId;
    final accounts = await svc.getAccounts();
    final accountName = input['account'] as String?;
    if (accountName != null) {
      for (final a in accounts) {
        if (a.name == accountName) accountId = a.id;
      }
      if (accountId == null) {
        return {
          'error':
              'unknown account "$accountName" — one of ${accounts.map((a) => a.name).join(', ')}'
        };
      }
    }
    final direction = input['direction'] as String?;
    if (direction != null && direction != 'debit' && direction != 'credit') {
      return {'error': 'direction must be debit or credit'};
    }
    final limit = ((input['limit'] as num?)?.toInt() ?? 30).clamp(1, 100);

    final rows = await svc.getTransactions(
      limit: limit,
      direction:
          direction == null ? null : TxDirection.values.byName(direction),
      filter: TransactionFilter(
        dateFrom: from,
        dateTo: to,
        accountId: accountId,
        categories: {
          if (input['category'] case final String c) c.toLowerCase(),
        },
      ),
    );
    final displayNames = {for (final a in accounts) a.id: a.displayName};
    return [
      for (final t in rows)
        {
          'date': t.occurredAt.toIso8601String().split('T').first,
          'amount': t.amount,
          'direction': t.direction.name,
          'account': displayNames[t.accountId] ?? 'unknown',
          'category': t.category,
          'note': t.note,
          if (t.isSplit) 'is_split': true,
          if (t.isSplit && t.ownShare != null) 'own_share': t.ownShare,
        }
    ];
  }

  Future<Object> _toolGetSpendSummary(Map<String, dynamic> input) async {
    final raw = input['month'] as String?;
    if (raw == null || !RegExp(r'^\d{4}-\d{2}$').hasMatch(raw)) {
      return {'error': 'month must be YYYY-MM'};
    }
    final month =
        DateTime(int.parse(raw.substring(0, 4)), int.parse(raw.substring(5)));
    final txs =
        await SupabaseService.instance.getTransactionsForMonth(month);
    final accounts = await SupabaseService.instance.getAccounts();
    final displayNames = {for (final a in accounts) a.id: a.displayName};

    var inP = 0, outP = 0;
    final byCategory = <String, int>{};
    final byAccount = <String, int>{};
    for (final t in txs.where((t) => t.isSpendOrIncome)) {
      final p = paiseFromDouble(t.amount);
      if (t.isCredit) {
        inP += p;
        continue;
      }
      outP += p;
      final personal = paiseFromDouble(
          t.isSplit ? (t.ownShare ?? t.amount) : t.amount);
      final cat = t.category ?? 'uncategorised';
      byCategory[cat] = (byCategory[cat] ?? 0) + personal;
      final acc = displayNames[t.accountId] ?? 'unknown';
      byAccount[acc] = (byAccount[acc] ?? 0) + personal;
    }
    return {
      'month': raw,
      'transaction_count': txs.length,
      'total_in': rupeesFromPaise(inP),
      'total_out': rupeesFromPaise(outP),
      'personal_spend_by_category':
          byCategory.map((k, v) => MapEntry(k, rupeesFromPaise(v))),
      'personal_spend_by_account':
          byAccount.map((k, v) => MapEntry(k, rupeesFromPaise(v))),
    };
  }

  Future<Object> _toolGetSettlements() async {
    final settlements = await SupabaseService.instance.getSettlements();
    return [
      for (final s in settlements.where((s) => s.netPaise != 0))
        {
          'person': s.name,
          'net': rupeesFromPaise(s.netPaise),
          'meaning': s.netPaise > 0
              ? 'they owe the user'
              : 'the user owes them',
        }
    ];
  }

  Future<Object> _toolGetBudgets() async {
    final svc = SupabaseService.instance;
    final budgets = await svc.getCategoryBudgets();
    final txs = await svc.getTransactionsForMonth(DateTime.now());
    final spendByCategory = <String, int>{};
    for (final t in txs) {
      if (t.isCredit || !t.isSpendOrIncome) continue;
      final personal = paiseFromDouble(
          t.isSplit ? (t.ownShare ?? t.amount) : t.amount);
      final cat = t.category ?? 'uncategorised';
      spendByCategory[cat] = (spendByCategory[cat] ?? 0) + personal;
    }
    return [
      for (final b in budgets)
        {
          'category': b.category,
          'monthly_target': b.monthlyAmount,
          'spent_this_month':
              rupeesFromPaise(spendByCategory[b.category] ?? 0),
          'percent_used': paiseFromDouble(b.monthlyAmount) > 0
              ? ((spendByCategory[b.category] ?? 0) *
                  100 ~/
                  paiseFromDouble(b.monthlyAmount))
              : 0,
        }
    ];
  }

  Future<Object> _toolGetRecurring() async {
    final recurring =
        await SupabaseService.instance.getRecurringPayments();
    return [
      for (final r in recurring)
        {
          'name': r.name,
          'amount': r.amount,
          'cadence': r.cadence.name,
          'category': r.category,
          'next_due': r.nextDue.toIso8601String().split('T').first,
          'days_until_due': r.daysUntilDue(),
        }
    ];
  }
}

/// One advisor turn's outcome: the assistant's text plus the full updated
/// message history (including tool exchanges) to send with the next turn.
class AdvisorReply {
  final String text;
  final List<Map<String, dynamic>> history;

  const AdvisorReply({required this.text, required this.history});
}

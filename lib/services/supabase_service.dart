import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/constants.dart';
import '../core/money.dart';
import '../demo/demo_mode.dart';
import '../models/account.dart';
import '../models/category_budget.dart';
import '../models/person.dart';
import '../models/recurring_payment.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';

/// Every read and write to Supabase, in one place.
class SupabaseService {
  SupabaseService._();
  static final SupabaseService instance = SupabaseService._();

  final _uuid = const Uuid();
  SupabaseClient get _client => supabase;

  /// PostgREST returns at most 1000 rows per request, so anything summed on
  /// the client has to be read page by page. [page] must use a stable order.
  Future<List<Map<String, dynamic>>> _fetchAll(
      Future<List<Map<String, dynamic>>> Function(int from, int to)
          page) async {
    const size = 1000;
    final all = <Map<String, dynamic>>[];
    while (true) {
      final rows = await page(all.length, all.length + size - 1);
      all.addAll(rows);
      if (rows.length < size) return all;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  //  AUTH
  // ═══════════════════════════════════════════════════════════════

  String? get currentUserId => _client.auth.currentUser?.id;

  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  /// Sign up with email & password, then seed the 3 fixed accounts.
  Future<void> signUp({required String email, required String password}) async {
    try {
      final res = await _client.auth.signUp(email: email, password: password);
      if (res.user == null) {
        debugPrint(
            '[SupabaseService] signUp: no user returned — email confirmation may be required');
        return;
      }
      await ensureDefaultAccounts();
    } catch (e) {
      debugPrint('[SupabaseService] signUp error: $e');
      rethrow;
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
      await ensureDefaultAccounts();
    } catch (e) {
      debugPrint('[SupabaseService] signIn error: $e');
      rethrow;
    }
  }

  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
      lastAccounts = const [];
    } catch (e) {
      debugPrint('[SupabaseService] signOut error: $e');
      rethrow;
    }
  }

  /// Deletes every row this user has, then the login, on the server
  /// (delete-account function). Afterwards this device is signed out.
  Future<void> deleteAccount() async {
    try {
      await _client.functions
          .invoke('delete-account', body: {'confirm': 'DELETE'})
          .timeout(const Duration(seconds: 40));
      final uid = currentUserId;
      // The login no longer exists, so only this device needs telling.
      await _client.auth.signOut(scope: SignOutScope.local);
      lastAccounts = const [];
      await (await SharedPreferences.getInstance()).remove('setup_done_$uid');
    } catch (e) {
      debugPrint('[SupabaseService] deleteAccount error: $e');
      rethrow;
    }
  }

  /// Where the reset email's link returns to. Must be listed under
  /// Authentication > URL Configuration > Redirect URLs in Supabase, and match
  /// the intent filter in AndroidManifest.xml.
  static String get passwordResetUrl => kIsWeb
      ? Uri.base.origin + Uri.base.path
      : 'spendsense://reset-password';

  Future<void> updatePassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
    } catch (e) {
      debugPrint('[SupabaseService] updatePassword error: $e');
      rethrow;
    }
  }

  Future<void> sendPasswordReset({required String email}) async {
    try {
      await _client.auth.resetPasswordForEmail(email,
          redirectTo: passwordResetUrl);
    } catch (e) {
      debugPrint('[SupabaseService] sendPasswordReset error: $e');
      rethrow;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  //  ACCOUNTS (a fixed set of three)
  // ═══════════════════════════════════════════════════════════════

  /// Create the three accounts for a user who has none. Someone with accounts
  /// is left alone: theirs may use older keys. Two calls at once are safe
  /// thanks to the unique (user_id, name) constraint.
  Future<void> ensureDefaultAccounts() async {
    try {
      final uid = currentUserId;
      if (uid == null) return;
      final existing = await _client
          .from('accounts')
          .select('id')
          .eq('user_id', uid)
          .limit(1);
      if (existing.isNotEmpty) return;
      final rows = kDefaultAccounts
          .map((a) => {
                'user_id': uid,
                'name': a.name,
                'display_name': a.displayName,
              })
          .toList();
      await _client
          .from('accounts')
          .upsert(rows, onConflict: 'user_id,name', ignoreDuplicates: true);
    } catch (e) {
      // Non-fatal: accounts may already exist, or offline — don't block login.
      debugPrint('[SupabaseService] ensureDefaultAccounts error: $e');
    }
  }

  /// The last loaded accounts, so Add opens without waiting for the network.
  List<Account> lastAccounts = const [];

  /// The spending account first.
  Future<List<Account>> getAccounts() async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final data = await _client
          .from('accounts')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: true);
      return lastAccounts = ((data as List?) ?? [])
          .map((e) => Account.fromJson(e))
          .toList()
        ..sort((a, b) =>
            accountSortIndex(a.name).compareTo(accountSortIndex(b.name)));
    } catch (e) {
      debugPrint('[SupabaseService] getAccounts error: $e');
      rethrow;
    }
  }

  /// Update user-editable account fields (display_name, icon,
  /// starting_balance, monthly_limit). Pass explicit null in [updates] to
  /// clear a nullable column (e.g. remove a monthly limit).
  Future<void> updateAccount(String id, Map<String, dynamic> updates) async {
    try {
      await _client.from('accounts').update(updates).eq('id', id);
    } catch (e) {
      debugPrint('[SupabaseService] updateAccount error: $e');
      rethrow;
    }
  }

  /// Balances from the `account_balances` view:
  /// starting_balance + sum of ledger transactions.
  /// Returns accountId -> balance. Throws on failure: a missing balance must
  /// never be mistaken for the starting balance.
  Future<Map<String, double>> getAccountBalances() async {
    try {
      final uid = currentUserId;
      if (uid == null) return {};
      final data = await _client
          .from('account_balances')
          .select()
          .eq('user_id', uid);
      return {
        for (final row in (data as List? ?? []))
          row['account_id'] as String:
              (row['balance'] as num?)?.toDouble() ?? 0,
      };
    } catch (e) {
      debugPrint('[SupabaseService] getAccountBalances error: $e');
      rethrow;
    }
  }

  /// Balance adjustment: the user states their real
  /// current balance; this creates one visible, filterable ledger
  /// transaction for the gap rather than silently editing starting_balance.
  /// Returns null (no-op) if the balances already match.
  Future<Transaction?> createBalanceAdjustment({
    required String accountId,
    required double currentBalance,
    required double actualBalance,
  }) async {
    // Paise math — no raw floating-point on money.
    final diffPaise =
        paiseFromDouble(actualBalance) - paiseFromDouble(currentBalance);
    if (diffPaise == 0) return null;
    final direction = diffPaise > 0 ? TxDirection.credit : TxDirection.debit;
    final note =
        'Balance corrected from $kRupeeSymbol${textFromPaise(paiseFromDouble(currentBalance))} to $kRupeeSymbol${textFromPaise(paiseFromDouble(actualBalance))}';
    return createTransaction(
      accountId: accountId,
      amount: rupeesFromPaise(diffPaise.abs()),
      direction: direction,
      category: 'adjustment',
      note: note,
      source: TxSource.adjustment,
    );
  }

  /// This calendar month's debit total per account,
  /// for the spending-limit warning. Returns accountId -> total spent.
  Future<Map<String, double>> getMonthlyDebitTotals() async {
    try {
      final uid = currentUserId;
      if (uid == null) return {};
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final nextMonth = DateTime(now.year, now.month + 1, 1);
      final data = await _fetchAll((from, to) => _client
          .from('transactions')
          .select('account_id, amount')
          .eq('user_id', uid)
          .eq('direction', 'debit')
          // A balance correction isn't an outflow; a transfer is.
          .neq('source', TxSource.adjustment.name)
          .gte('occurred_at', monthStart.toUtc().toIso8601String())
          .lt('occurred_at', nextMonth.toUtc().toIso8601String())
          .order('id')
          .range(from, to));
      final paise = <String, int>{};
      for (final row in data) {
        final accountId = row['account_id'] as String;
        paise[accountId] = (paise[accountId] ?? 0) +
            paiseFromDouble((row['amount'] as num).toDouble());
      }
      return paise.map((k, v) => MapEntry(k, rupeesFromPaise(v)));
    } catch (e) {
      debugPrint('[SupabaseService] getMonthlyDebitTotals error: $e');
      rethrow;
    }
  }

  /// All transactions occurring within [month] (any day in that month).
  /// Used by the dashboard's category/account breakdown and the month
  /// summary — unlike getTransactions(), not capped to a small "recent" page.
  Future<List<Transaction>> getTransactionsForMonth(DateTime month) async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final start = DateTime(month.year, month.month, 1);
      final end = DateTime(month.year, month.month + 1, 1);
      final data = await _fetchAll((from, to) => _client
          .from('transactions')
          .select()
          .eq('user_id', uid)
          .gte('occurred_at', start.toUtc().toIso8601String())
          .lt('occurred_at', end.toUtc().toIso8601String())
          .order('occurred_at', ascending: false)
          .order('id')
          .range(from, to));
      return data.map((e) => Transaction.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] getTransactionsForMonth error: $e');
      rethrow;
    }
  }

  /// Every transaction from [start] up to but not including [end].
  Future<List<Transaction>> getTransactionsBetween(
      DateTime start, DateTime end) async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final data = await _fetchAll((from, to) => _client
          .from('transactions')
          .select()
          .eq('user_id', uid)
          .gte('occurred_at', start.toUtc().toIso8601String())
          .lt('occurred_at', end.toUtc().toIso8601String())
          .order('occurred_at', ascending: false)
          .order('id')
          .range(from, to));
      return data.map((e) => Transaction.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] getTransactionsBetween error: $e');
      rethrow;
    }
  }

  /// Whether [accountId] has any entry: its starting balance is then fixed
  /// (corrections go through a visible adjustment).
  Future<bool> accountHasEntries(String accountId) async {
    try {
      final data = await _client
          .from('transactions')
          .select('id')
          .eq('account_id', accountId)
          .limit(1);
      return data.isNotEmpty;
    } catch (e) {
      debugPrint('[SupabaseService] accountHasEntries error: $e');
      rethrow;
    }
  }

  /// Most recent stored summary for [month],
  /// or null if "Explain my month" hasn't been run for it yet.
  Future<String?> getMonthlySummary(DateTime month) async {
    try {
      final uid = currentUserId;
      if (uid == null) return null;
      final monthDate = DateTime(month.year, month.month, 1);
      final data = await _client
          .from('monthly_summaries')
          .select('summary_text')
          .eq('user_id', uid)
          .eq('month', monthDate.toIso8601String().split('T').first)
          .order('generated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return data?['summary_text'] as String?;
    } catch (e) {
      debugPrint('[SupabaseService] getMonthlySummary error: $e');
      rethrow;
    }
  }

  Future<void> saveMonthlySummary(DateTime month, String summaryText) async {
    try {
      final uid = currentUserId;
      if (uid == null) return;
      final monthDate = DateTime(month.year, month.month, 1);
      await _client.from('monthly_summaries').insert({
        'user_id': uid,
        'month': monthDate.toIso8601String().split('T').first,
        'summary_text': summaryText,
      });
    } catch (e) {
      debugPrint('[SupabaseService] saveMonthlySummary error: $e');
      rethrow;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  //  TRANSACTIONS
  // ═══════════════════════════════════════════════════════════════

  /// A new row id. Screens create it once per entry, so pressing Save again
  /// after a failure updates the same row instead of adding a second one.
  String newId() => _uuid.v4();

  /// Insert a manual transaction, with its receivables when [people] is given,
  /// as one all-or-nothing database call. Returns the created row.
  Future<Transaction?> createTransaction({
    String? id,
    List<SplitPersonInput>? people,
    required String accountId,
    required double amount,
    required TxDirection direction,
    String? category,
    String? note,
    String? merchantRaw,
    TxSource source = TxSource.manual,
    bool isSplit = false,
    double? ownShare,
    double? splitTotal,
    int? splitCount,
    DateTime? occurredAt,
  }) async {
    try {
      final uid = currentUserId;
      if (uid == null) return null;
      final tx = Transaction(
        id: id ?? newId(),
        userId: uid,
        accountId: accountId,
        amount: amount,
        direction: direction,
        category: category,
        note: note,
        merchantRaw: merchantRaw,
        source: source,
        isSplit: isSplit,
        ownShare: ownShare,
        splitTotal: splitTotal,
        splitCount: splitCount,
        occurredAt: occurredAt ?? DateTime.now(),
      );
      await saveTransaction(tx, people: people);
      return tx;
    } catch (e) {
      debugPrint('[SupabaseService] createTransaction error: $e');
      rethrow;
    }
  }

  /// Create or update [tx] and its receivables in one database transaction
  /// (save_transaction, migration 008). [people]: null leaves the links alone,
  /// an empty list removes them. The database rejects a split that does not
  /// reconcile, a changed settled share, and a changed repayment amount.
  Future<void> saveTransaction(Transaction tx,
      {List<SplitPersonInput>? people}) async {
    try {
      await _client.rpc('save_transaction', params: {
        'p_tx': tx.toJson(),
        'p_links': people == null
            ? null
            : [
                for (final p in people)
                  {'name': p.name, 'amount': p.amountRupees},
              ],
      });
    } catch (e) {
      debugPrint('[SupabaseService] saveTransaction error: $e');
      rethrow;
    }
  }

  /// Save several transactions in one statement: all of them or none.
  Future<void> saveTransactions(List<Transaction> txs) async {
    try {
      await _client
          .from('transactions')
          .upsert([for (final tx in txs) tx.toJson()]);
    } catch (e) {
      debugPrint('[SupabaseService] saveTransactions error: $e');
      rethrow;
    }
  }

  Future<void> deleteTransaction(String id) async {
    try {
      await _client.from('transactions').delete().eq('id', id);
    } catch (e) {
      debugPrint('[SupabaseService] deleteTransaction error: $e');
      rethrow;
    }
  }

  /// Both sides of a transfer in one statement, so half of one can't be left.
  Future<void> deleteTransfer(Transfer transfer) async {
    try {
      await _client
          .from('transactions')
          .delete()
          .inFilter('id', [transfer.out.id, transfer.into.id]);
    } catch (e) {
      debugPrint('[SupabaseService] deleteTransfer error: $e');
      rethrow;
    }
  }

  /// Recent transactions, newest first. When [filter] is non-null and
  /// non-empty, applies its date range / account / category constraints
  ///. Returns at most [limit] rows (max 1000): a full
  /// result means there may be more.
  Future<List<Transaction>> getTransactions({
    int limit = 50,
    TransactionFilter? filter,
    TxDirection? direction,
  }) async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      var query = _client.from('transactions').select().eq('user_id', uid);

      if (direction != null) query = query.eq('direction', direction.name);

      if (filter != null) {
        if (filter.dateFrom != null) {
          final start = DateTime(
              filter.dateFrom!.year, filter.dateFrom!.month, filter.dateFrom!.day);
          query = query.gte('occurred_at', start.toUtc().toIso8601String());
        }
        if (filter.dateTo != null) {
          final endExclusive = DateTime(
                  filter.dateTo!.year, filter.dateTo!.month, filter.dateTo!.day)
              .add(const Duration(days: 1));
          query = query.lt('occurred_at', endExclusive.toUtc().toIso8601String());
        }
        if (filter.accountId != null) {
          query = query.eq('account_id', filter.accountId!);
        }
        if (filter.categories.isNotEmpty) {
          query = query.inFilter('category', filter.categories.toList());
        }
        // Quoted, so commas and brackets in the text can't end the filter;
        // wildcards are dropped so they match nothing surprising.
        final text =
            filter.query.replaceAll(RegExp(r'[%_*"\\]'), ' ').trim();
        if (text.isNotEmpty) {
          query = query
              .or('note.ilike."%$text%",category.ilike."%$text%"');
        }
      }

      final data = await query
          .order('occurred_at', ascending: false)
          .order('id')
          .limit(limit);
      return ((data as List?) ?? [])
          .map((e) => Transaction.fromJson(e))
          .toList();
    } catch (e) {
      debugPrint('[SupabaseService] getTransactions error: $e');
      rethrow;
    }
  }

  /// Distinct, non-null categories the user has actually used — for
  /// populating the filter's category dropdown with real values, not just
  /// the suggestion list.
  Future<List<String>> getDistinctCategories() async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final data = await _fetchAll((from, to) => _client
          .from('transactions')
          .select('category')
          .eq('user_id', uid)
          .not('category', 'is', null)
          .order('id')
          .range(from, to));
      final set = <String>{};
      for (final row in data) {
        final c = row['category'] as String?;
        if (c != null && c.isNotEmpty) set.add(c);
      }
      final list = set.toList()..sort();
      return list;
    } catch (e) {
      debugPrint('[SupabaseService] getDistinctCategories error: $e');
      rethrow;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  //  PEOPLE & SETTLE-UP
  // ═══════════════════════════════════════════════════════════════

  Future<List<Person>> getPeople() async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final data = await _client
          .from('people')
          .select()
          .eq('user_id', uid)
          .order('name', ascending: true);
      return ((data as List?) ?? []).map((e) => Person.fromJson(e)).toList();
    } catch (e) {
      debugPrint('[SupabaseService] getPeople error: $e');
      rethrow;
    }
  }

  /// Get-or-create by name; idempotent via the unique (user_id, name)
  /// constraint.
  Future<Person?> getOrCreatePerson(String name) async {
    try {
      final uid = currentUserId;
      if (uid == null) return null;
      final data = await _client
          .from('people')
          .upsert({'user_id': uid, 'name': name}, onConflict: 'user_id,name')
          .select()
          .single();
      return Person.fromJson(data);
    } catch (e) {
      debugPrint('[SupabaseService] getOrCreatePerson error: $e');
      rethrow;
    }
  }

  /// People linked to one transaction, with names, for the edit form.
  Future<List<TransactionPersonLink>> getTransactionPeople(
      String transactionId) async {
    try {
      final data = await _client
          .from('transaction_people')
          .select('*, people(name)')
          .eq('transaction_id', transactionId)
          .order('created_at', ascending: true);
      return ((data as List?) ?? [])
          .map((e) => TransactionPersonLink.fromJson(e))
          .toList();
    } catch (e) {
      debugPrint('[SupabaseService] getTransactionPeople error: $e');
      rethrow;
    }
  }

  /// Unsettled positions aggregated per person, for the dashboard card.
  /// All math in integer paise. Shares add to a position; linked
  /// repayments (kind = 'repayment') subtract from it.
  Future<List<PersonSettlement>> getSettlements() async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final data = await _fetchAll((from, to) => _client
          .from('transaction_people')
          .select('person_id, amount, direction, kind, people(name)')
          .eq('user_id', uid)
          .eq('settled', false)
          .order('id')
          .range(from, to));

      final owesMe = <String, int>{};
      final iOwe = <String, int>{};
      final names = <String, String>{};
      for (final row in data) {
        final personId = row['person_id'] as String;
        final paise = paiseFromDouble((row['amount'] as num).toDouble());
        names[personId] =
            (row['people'] as Map<String, dynamic>?)?['name'] as String? ??
                'Unknown';
        final isRepayment = row['kind'] == SettleKind.repayment.wire;
        final signed = isRepayment ? -paise : paise;
        if (row['direction'] == SettleDirection.iOwe.wire) {
          iOwe[personId] = (iOwe[personId] ?? 0) + signed;
        } else {
          owesMe[personId] = (owesMe[personId] ?? 0) + signed;
        }
      }

      final settlements = names.entries
          .map((e) => PersonSettlement(
                personId: e.key,
                name: e.value,
                owesMePaise: owesMe[e.key] ?? 0,
                iOwePaise: iOwe[e.key] ?? 0,
              ))
          .toList()
        ..sort((a, b) => b.netPaise.abs().compareTo(a.netPaise.abs()));
      return settlements;
    } catch (e) {
      debugPrint('[SupabaseService] getSettlements error: $e');
      rethrow;
    }
  }

  /// Everything recorded with people, settled or not, for the People tab and
  /// one person's page ([personId]).
  Future<List<PersonHistory>> getPeopleHistory({String? personId}) async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final data = await _fetchAll((from, to) {
        var query = _client
            .from('transaction_people')
            .select('*, people(name), transactions(*)')
            .eq('user_id', uid);
        if (personId != null) query = query.eq('person_id', personId);
        return query.order('id').range(from, to);
      });
      return PersonHistory.group(data.map(PersonEntry.fromJson).toList());
    } catch (e) {
      debugPrint('[SupabaseService] getPeopleHistory error: $e');
      rethrow;
    }
  }

  /// Standalone payable: someone else paid a shared bill and the
  /// user owes them their share. NO transaction is created — no money moved
  /// yet, so zero ledger/balance impact. The payable is settled later via
  /// recordRepayment, which creates the real debit.
  Future<void> createStandalonePayable({
    required String name,
    required int amountPaise,
    String? note,
  }) async {
    final uid = currentUserId;
    if (uid == null) return;
    final person = await getOrCreatePerson(name);
    if (person == null) return;
    await _client.from('transaction_people').insert({
      'user_id': uid,
      'person_id': person.id,
      // transaction_id intentionally omitted (null) — payables stand alone.
      'amount': rupeesFromPaise(amountPaise),
      'direction': SettleDirection.iOwe.wire,
      'kind': SettleKind.share.wire,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
  }

  /// Record a repayment against one person's outstanding balance
  ///: a real ledger transaction in [accountId] plus the
  /// linked repayment row, saved as one unit (record_repayment, migration 008).
  /// The database reads the current position itself, so it can never be
  /// over-repaid; landing on exactly zero settles that person's history.
  Future<void> recordRepayment({
    required PersonSettlement settlement,
    required String accountId,
    required int amountPaise,
  }) async {
    try {
      await _client.rpc('record_repayment', params: {
        'p_tx_id': newId(),
        'p_person_id': settlement.personId,
        'p_account_id': accountId,
        'p_amount': rupeesFromPaise(amountPaise),
      });
    } catch (e) {
      debugPrint('[SupabaseService] recordRepayment error: $e');
      rethrow;
    }
  }

  /// Mark all of one person's unsettled entries settled. Informational
  /// only — never touches account balances.
  Future<void> settlePerson(String personId) async {
    try {
      final uid = currentUserId;
      if (uid == null) return;
      await _client
          .from('transaction_people')
          .update({
            'settled': true,
            'settled_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', uid)
          .eq('person_id', personId)
          .eq('settled', false);
    } catch (e) {
      debugPrint('[SupabaseService] settlePerson error: $e');
      rethrow;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  //  CATEGORY BUDGETS
  // ═══════════════════════════════════════════════════════════════

  Future<List<CategoryBudget>> getCategoryBudgets() async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      final data = await _client
          .from('category_budgets')
          .select()
          .eq('user_id', uid)
          .order('category', ascending: true);
      return ((data as List?) ?? [])
          .map((e) => CategoryBudget.fromJson(e))
          .toList();
    } catch (e) {
      debugPrint('[SupabaseService] getCategoryBudgets error: $e');
      rethrow;
    }
  }

  /// One budget per category (unique user_id + category): setting a target
  /// for an already-budgeted category overwrites it.
  Future<void> upsertCategoryBudget({
    required String category,
    required double monthlyAmount,
  }) async {
    try {
      final uid = currentUserId;
      if (uid == null) return;
      await _client.from('category_budgets').upsert({
        'user_id': uid,
        'category': category,
        'monthly_amount': monthlyAmount,
      }, onConflict: 'user_id,category');
    } catch (e) {
      debugPrint('[SupabaseService] upsertCategoryBudget error: $e');
      rethrow;
    }
  }

  Future<void> deleteCategoryBudget(String id) async {
    try {
      await _client.from('category_budgets').delete().eq('id', id);
    } catch (e) {
      debugPrint('[SupabaseService] deleteCategoryBudget error: $e');
      rethrow;
    }
  }

  // ═══════════════════════════════════════════════════════════════
  //  RECURRING PAYMENTS
  // ═══════════════════════════════════════════════════════════════

  Future<List<RecurringPayment>> getRecurringPayments(
      {bool activeOnly = true}) async {
    try {
      final uid = currentUserId;
      if (uid == null) return [];
      var query =
          _client.from('recurring_payments').select().eq('user_id', uid);
      if (activeOnly) query = query.eq('active', true);
      final data = await query.order('next_due', ascending: true);
      return ((data as List?) ?? [])
          .map((e) => RecurringPayment.fromJson(e))
          .toList();
    } catch (e) {
      debugPrint('[SupabaseService] getRecurringPayments error: $e');
      rethrow;
    }
  }

  Future<void> createRecurringPayment({
    required String name,
    required double amount,
    String? accountId,
    String? category,
    required RecurringCadence cadence,
    required DateTime nextDue,
  }) async {
    try {
      final uid = currentUserId;
      if (uid == null) return;
      await _client.from('recurring_payments').insert({
        'user_id': uid,
        'name': name,
        'amount': amount,
        'account_id': accountId,
        'category': category,
        'cadence': cadence.name,
        'next_due': _dateOnly(nextDue),
        'anchor_day': nextDue.day,
      });
    } catch (e) {
      debugPrint('[SupabaseService] createRecurringPayment error: $e');
      rethrow;
    }
  }

  /// Pass explicit null in [updates] to clear a nullable column; set
  /// {'active': false} to archive (soft — history stays).
  Future<void> updateRecurringPayment(
      String id, Map<String, dynamic> updates) async {
    try {
      await _client.from('recurring_payments').update(updates).eq('id', id);
    } catch (e) {
      debugPrint('[SupabaseService] updateRecurringPayment error: $e');
      rethrow;
    }
  }

  /// After "Log payment" saved [transactionId]: advance next_due by
  /// one cadence — anchored to the schedule, not the payment date — and
  /// link the transaction.
  Future<void> markRecurringPaid(
      RecurringPayment payment, String transactionId) async {
    try {
      await _client.from('recurring_payments').update({
        'next_due': _dateOnly(
            RecurringPayment.advance(payment.nextDue, payment.cadence,
                anchorDay: payment.anchorDay)),
        'anchor_day': payment.anchorDay ?? payment.nextDue.day,
        'last_paid_transaction_id': transactionId,
      }).eq('id', payment.id);
    } catch (e) {
      debugPrint('[SupabaseService] markRecurringPaid error: $e');
      rethrow;
    }
  }

  /// Postgres `date` column format (yyyy-MM-dd, no time component).
  String _dateOnly(DateTime d) =>
      DateTime(d.year, d.month, d.day).toIso8601String().split('T').first;
}

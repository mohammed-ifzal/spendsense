import 'package:flutter/widgets.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../models/account.dart';
import '../../models/parsed_transaction.dart';
import '../../models/transaction.dart';
import '../../services/supabase_service.dart';

/// One editable line on Check and save: a payment, or a transfer between two
/// own accounts, which is saved as two entries.
class EntryDraft {
  /// Fixed ids: pressing Save again after a failure can't duplicate a row.
  final String id = SupabaseService.instance.newId();
  final String _creditId = SupabaseService.instance.newId();

  final amount = TextEditingController();
  final note = TextEditingController();
  final ownShare = TextEditingController();
  String? category;
  String accountId;

  /// Where a transfer goes; null for a payment.
  String? toAccountId;
  final String? _toNote;
  TxDirection direction;
  DateTime occurredAt;
  final bool _parsedSplit;
  final int? splitCount;

  EntryDraft._({
    required ParsedTransaction from,
    required this.accountId,
    this.toAccountId,
    String? toNote,
  })  : _toNote = toNote,
        category = from.category,
        direction = from.direction,
        occurredAt = _withNowTime(from.occurredOn),
        _parsedSplit = from.isSplit,
        splitCount = from.splitCount {
    if (from.amount != null) {
      amount.text = moneyInput(paiseFromDouble(from.amount!));
    }
    if (from.ownShare != null) {
      ownShare.text = moneyInput(paiseFromDouble(from.ownShare!));
    }
    note.text = from.note ?? '';
  }

  /// Parsed dates are date-only; keep the current time of day.
  static DateTime _withNowTime(DateTime? date) {
    final now = DateTime.now();
    return date == null
        ? now
        : DateTime(date.year, date.month, date.day, now.hour, now.minute);
  }

  /// The parser gives a transfer as a debit and a credit. Two that match
  /// become one line; anything unclear stays as separate entries.
  static List<EntryDraft> fromParsed(
      List<ParsedTransaction> parsed, List<Account> accounts) {
    String accountFor(ParsedTransaction p) =>
        (accounts.where((a) => a.name == p.accountName).firstOrNull ??
                accounts.spending ??
                accounts.first)
            .id;
    bool pairs(ParsedTransaction a, ParsedTransaction b) =>
        a.category == 'transfer' &&
        b.category == 'transfer' &&
        a.direction != b.direction &&
        a.amount != null &&
        a.amount == b.amount &&
        a.occurredOn == b.occurredOn &&
        a.accountName != null &&
        b.accountName != null &&
        accountFor(a) != accountFor(b);

    final rest = [...parsed];
    final out = <EntryDraft>[];
    while (rest.isNotEmpty) {
      final p = rest.removeAt(0);
      final i = rest.indexWhere((o) => pairs(p, o));
      if (i == -1) {
        out.add(EntryDraft._(from: p, accountId: accountFor(p)));
        continue;
      }
      final other = rest.removeAt(i);
      final (debit, credit) =
          p.direction == TxDirection.debit ? (p, other) : (other, p);
      out.add(EntryDraft._(
        from: debit,
        accountId: accountFor(debit),
        toAccountId: accountFor(credit),
        toNote: credit.note,
      ));
    }
    return out;
  }

  void dispose() {
    amount.dispose();
    note.dispose();
    ownShare.dispose();
  }

  bool get isTransfer => toAccountId != null;
  int? get amountPaise => paiseFromText(amount.text);

  /// A split is always money out.
  bool get isSplit =>
      _parsedSplit && !isTransfer && direction == TxDirection.debit;

  /// Why this can't be saved, in words; null when it can.
  String? get problem {
    final paise = amountPaise;
    if (paise == null) return 'Enter a valid amount, with at most 2 decimals.';
    if (paise <= 0) return 'The amount must be more than ₹0.00.';
    if (isTransfer && accountId == toAccountId) {
      return 'Choose two different accounts.';
    }
    if (isSplit && ownShare.text.trim().isNotEmpty) {
      final own = paiseFromText(ownShare.text);
      if (own == null || own < 0 || own > paise) {
        return 'Your share must be between ₹0.00 and the amount.';
      }
    }
    return null;
  }

  /// The rows to save. Only call when [problem] is null.
  List<Transaction> toTransactions(
      {required String userId, required String rawText}) {
    final rupees = rupeesFromPaise(amountPaise!);
    final own = isSplit ? paiseFromText(ownShare.text) : null;
    String? clean(String? s) => s == null || s.trim().isEmpty ? null : s.trim();

    Transaction row(String id, String account, TxDirection direction,
            String? note) =>
        Transaction(
          id: id,
          userId: userId,
          accountId: account,
          amount: rupees,
          direction: direction,
          category: clean(category)?.toLowerCase(),
          note: clean(note),
          // Every entry from the sentence keeps the same text.
          merchantRaw: rawText,
          isSplit: isSplit,
          ownShare: own == null ? null : rupeesFromPaise(own),
          splitTotal: isSplit ? rupees : null,
          splitCount: isSplit ? splitCount : null,
          occurredAt: occurredAt,
        );

    if (!isTransfer) return [row(id, accountId, direction, note.text)];
    return [
      row(id, accountId, TxDirection.debit, note.text),
      row(_creditId, toAccountId!, TxDirection.credit, _toNote ?? note.text),
    ];
  }
}

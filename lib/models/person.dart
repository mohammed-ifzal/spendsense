// Settle-up. People are labels only — no auth,
// no sharing. Settlement rows are a parallel IOU ledger and never affect
// account balances. All amounts here are integer paise (core/money.dart).

import '../core/money.dart';
import 'transaction.dart';

enum SettleDirection {
  owesMe('owes_me'),
  iOwe('i_owe');

  final String wire;
  const SettleDirection(this.wire);

  static SettleDirection fromWire(String value) =>
      value == 'i_owe' ? SettleDirection.iOwe : SettleDirection.owesMe;
}

/// A transaction_people row is either someone's share of a split bill, or a
/// repayment linked to that person which reduces their outstanding balance.
enum SettleKind {
  share('share'),
  repayment('repayment');

  final String wire;
  const SettleKind(this.wire);

  static SettleKind fromWire(String? value) =>
      value == 'repayment' ? SettleKind.repayment : SettleKind.share;
}

class Person {
  final String id;
  final String userId;
  final String name;

  const Person({required this.id, required this.userId, required this.name});

  factory Person.fromJson(Map<String, dynamic> json) => Person(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        name: json['name'] as String,
      );
}

/// One person's row on one transaction, as stored in transaction_people
/// (joined with the person's name for display).
class TransactionPersonLink {
  final String id;
  final String transactionId;
  final String personId;
  final String personName;
  final int amountPaise;
  final SettleDirection direction;
  final SettleKind kind;
  final bool settled;

  const TransactionPersonLink({
    required this.id,
    required this.transactionId,
    required this.personId,
    required this.personName,
    required this.amountPaise,
    required this.direction,
    required this.kind,
    required this.settled,
  });

  factory TransactionPersonLink.fromJson(Map<String, dynamic> json) =>
      TransactionPersonLink(
        id: json['id'] as String,
        transactionId: json['transaction_id'] as String,
        personId: json['person_id'] as String,
        personName:
            (json['people'] as Map<String, dynamic>?)?['name'] as String? ??
                'Unknown',
        amountPaise: paiseFromDouble((json['amount'] as num).toDouble()),
        direction: SettleDirection.fromWire(json['direction'] as String),
        kind: SettleKind.fromWire(json['kind'] as String?),
        settled: json['settled'] as bool? ?? false,
      );
}

/// Input for linking a person's share to a transaction from the entry form.
class SplitPersonInput {
  final String name;
  final int amountPaise;
  final SettleDirection direction;

  const SplitPersonInput({
    required this.name,
    required this.amountPaise,
    required this.direction,
  });

  /// Rupee value for the numeric(12,2) column.
  double get amountRupees => rupeesFromPaise(amountPaise);

  /// Stable key for change detection (skip rewriting links — and losing
  /// settled flags — when the user didn't touch the split section).
  String get signature => '$name|$amountPaise|${direction.wire}';
}

/// Aggregated unsettled position against one person (dashboard card).
/// Shares add to the position; linked repayments subtract from it.
class PersonSettlement {
  final String personId;
  final String name;
  final int owesMePaise; // shares they owe minus their repayments to me
  final int iOwePaise; // shares I owe minus my repayments to them

  const PersonSettlement({
    required this.personId,
    required this.name,
    required this.owesMePaise,
    required this.iOwePaise,
  });

  /// Positive = they owe you; negative = you owe them.
  int get netPaise => owesMePaise - iOwePaise;
}

/// One transaction_people row with the entry it belongs to. A standalone
/// payable ("someone paid for me") has no entry, only its own [note].
class PersonEntry {
  final String id;
  final String personId;
  final String personName;
  final int amountPaise;
  final SettleDirection direction;
  final SettleKind kind;
  final bool settled;
  final DateTime? settledAt;
  final DateTime createdAt;
  final String? note;
  final Transaction? transaction;

  const PersonEntry({
    required this.id,
    required this.personId,
    required this.personName,
    required this.amountPaise,
    required this.direction,
    required this.kind,
    required this.settled,
    this.settledAt,
    required this.createdAt,
    this.note,
    this.transaction,
  });

  factory PersonEntry.fromJson(Map<String, dynamic> json) => PersonEntry(
        id: json['id'] as String,
        personId: json['person_id'] as String,
        personName:
            (json['people'] as Map<String, dynamic>?)?['name'] as String? ??
                'Unknown',
        amountPaise: paiseFromDouble((json['amount'] as num).toDouble()),
        direction: SettleDirection.fromWire(json['direction'] as String),
        kind: SettleKind.fromWire(json['kind'] as String?),
        settled: json['settled'] as bool? ?? false,
        settledAt: json['settled_at'] == null
            ? null
            : DateTime.parse(json['settled_at'] as String).toLocal(),
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
        note: json['note'] as String?,
        transaction: json['transactions'] == null
            ? null
            : Transaction.fromJson(
                json['transactions'] as Map<String, dynamic>),
      );

  bool get isRepayment => kind == SettleKind.repayment;

  DateTime get date => transaction?.occurredAt ?? createdAt;

  /// "Dinner at Truffles", "Cab to the airport", or a plain fallback.
  String get title {
    final own = note?.trim() ?? '';
    if (own.isNotEmpty) return own;
    final tx = transaction?.note?.trim() ?? '';
    if (tx.isNotEmpty) return tx;
    return direction == SettleDirection.iOwe ? 'They paid for you' : 'Shared bill';
  }
}

/// Everything recorded with one person, newest first.
class PersonHistory {
  final String personId;
  final String name;
  final List<PersonEntry> entries;

  const PersonHistory({
    required this.personId,
    required this.name,
    required this.entries,
  });

  /// Groups rows by person, newest entry first within each.
  static List<PersonHistory> group(List<PersonEntry> rows) {
    final byPerson = <String, List<PersonEntry>>{};
    for (final r in rows) {
      (byPerson[r.personId] ??= []).add(r);
    }
    return [
      for (final e in byPerson.entries)
        PersonHistory(
          personId: e.key,
          name: e.value.first.personName,
          entries: e.value..sort((a, b) => b.date.compareTo(a.date)),
        ),
    ];
  }

  Iterable<PersonEntry> get _unsettled => entries.where((e) => !e.settled);

  /// Shares still open. Partial repayments are not subtracted per bill; they
  /// show in [settlement].
  List<PersonEntry> get open =>
      _unsettled.where((e) => !e.isRepayment).toList();

  /// Repayments and settled shares.
  List<PersonEntry> get earlier =>
      entries.where((e) => e.settled || e.isRepayment).toList();

  /// Same rule as SupabaseService.getSettlements: shares add, linked
  /// repayments subtract, settled rows don't count.
  PersonSettlement get settlement {
    var owesMe = 0, iOwe = 0;
    for (final e in _unsettled) {
      final signed = e.isRepayment ? -e.amountPaise : e.amountPaise;
      if (e.direction == SettleDirection.iOwe) {
        iOwe += signed;
      } else {
        owesMe += signed;
      }
    }
    return PersonSettlement(
        personId: personId, name: name, owesMePaise: owesMe, iOwePaise: iOwe);
  }

  bool get isSettled => settlement.netPaise == 0;

  DateTime? get lastSettledAt {
    DateTime? last;
    for (final e in entries) {
      final at = e.settledAt;
      if (at != null && (last == null || at.isAfter(last))) last = at;
    }
    return last;
  }

  /// "Truffles and 1 more".
  String get openSummary {
    final o = open;
    if (o.isEmpty) return 'Repayment to sort out';
    return o.length == 1 ? o.first.title : '${o.first.title} and ${o.length - 1} more';
  }
}

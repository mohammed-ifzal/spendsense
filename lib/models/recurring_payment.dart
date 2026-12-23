enum RecurringCadence {
  weekly,
  monthly,
  yearly;

  String get label => name;
}

/// Recurring payment: a known repeating cost —
/// tracked separately from the ledger. Logging a payment creates a normal
/// transaction and advances [nextDue] by one cadence.
class RecurringPayment {
  final String id;
  final String userId;
  final String name;

  /// Expected amount — prefills the transaction form, editable at log time.
  final double amount;

  final String? accountId;
  final String? category;
  final RecurringCadence cadence;
  final DateTime nextDue; // date-only

  /// Day of month the schedule belongs to; null on rows older than
  /// migration 008 (then nextDue's own day is used).
  final int? anchorDay;
  final String? lastPaidTransactionId;
  final bool active;
  final DateTime? createdAt;

  const RecurringPayment({
    required this.id,
    required this.userId,
    required this.name,
    required this.amount,
    this.accountId,
    this.category,
    required this.cadence,
    required this.nextDue,
    this.anchorDay,
    this.lastPaidTransactionId,
    this.active = true,
    this.createdAt,
  });

  factory RecurringPayment.fromJson(Map<String, dynamic> json) =>
      RecurringPayment(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        name: json['name'] as String,
        amount: (json['amount'] as num).toDouble(),
        accountId: json['account_id'] as String?,
        category: json['category'] as String?,
        cadence:
            RecurringCadence.values.byName(json['cadence'] as String),
        nextDue: DateTime.parse(json['next_due'] as String),
        anchorDay: (json['anchor_day'] as num?)?.toInt(),
        lastPaidTransactionId: json['last_paid_transaction_id'] as String?,
        active: json['active'] as bool? ?? true,
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'] as String)
            : null,
      );

  /// One cadence after [from] — anchored to the schedule, so rent due on
  /// the 1st stays on the 1st even when paid late (callers advance from
  /// nextDue, not from the payment date). Month-end days clamp (31 Jan →
  /// 28 Feb) instead of overflowing into the next month; [anchorDay] is the
  /// original day, so the schedule returns to the 31st afterwards.
  static DateTime advance(DateTime from, RecurringCadence cadence,
      {int? anchorDay}) {
    switch (cadence) {
      case RecurringCadence.weekly:
        return from.add(const Duration(days: 7));
      case RecurringCadence.monthly:
        return _addMonths(from, 1, anchorDay ?? from.day);
      case RecurringCadence.yearly:
        return _addMonths(from, 12, anchorDay ?? from.day);
    }
  }

  static DateTime _addMonths(DateTime d, int months, int day) {
    final y = d.year + ((d.month - 1 + months) ~/ 12);
    final m = (d.month - 1 + months) % 12 + 1;
    final lastDay = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day > lastDay ? lastDay : day);
  }

  int daysUntilDue([DateTime? now]) {
    final today = now ?? DateTime.now();
    return DateTime(nextDue.year, nextDue.month, nextDue.day)
        .difference(DateTime(today.year, today.month, today.day))
        .inDays;
  }

  bool get isOverdue => daysUntilDue() < 0;
}

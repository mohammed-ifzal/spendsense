enum TxDirection { debit, credit }

enum TxSource { manual, notification, cash, adjustment }

class Transaction {
  final String id;
  final String userId;
  final String accountId;

  /// Core rule: ALWAYS the real money that moved,
  /// matching the bank statement — never a personal share.
  final double amount;

  final TxDirection direction;
  final String? category;
  final String? note;
  final String? merchantRaw;
  final TxSource source;

  /// Split metadata: [ownShare] is the user's true personal
  /// portion of a split bill, used for spend analytics; null when not split.
  final bool isSplit;
  final double? ownShare;
  final double? splitTotal;
  final int? splitCount;

  final DateTime occurredAt;
  final DateTime? createdAt;

  const Transaction({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.amount,
    required this.direction,
    this.category,
    this.note,
    this.merchantRaw,
    this.source = TxSource.manual,
    this.isSplit = false,
    this.ownShare,
    this.splitTotal,
    this.splitCount,
    required this.occurredAt,
    this.createdAt,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) => Transaction(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        accountId: json['account_id'] as String,
        amount: (json['amount'] as num).toDouble(),
        direction: TxDirection.values.byName(json['direction'] as String),
        category: json['category'] as String?,
        note: json['note'] as String?,
        merchantRaw: json['merchant_raw'] as String?,
        source: TxSource.values.byName(json['source'] as String? ?? 'manual'),
        isSplit: json['is_split'] as bool? ?? false,
        ownShare: (json['own_share'] as num?)?.toDouble(),
        splitTotal: (json['split_total'] as num?)?.toDouble(),
        splitCount: (json['split_count'] as num?)?.toInt(),
        occurredAt: DateTime.parse(json['occurred_at'] as String).toLocal(),
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'] as String).toLocal()
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'account_id': accountId,
        'amount': amount,
        'direction': direction.name,
        'category': category,
        'note': note,
        'merchant_raw': merchantRaw,
        'source': source.name,
        'is_split': isSplit,
        'own_share': ownShare,
        'split_total': splitTotal,
        'split_count': splitCount,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
      };

  bool get isCredit => direction == TxDirection.credit;

  /// A balance correction, not money that was spent or earned.
  bool get isAdjustment => source == TxSource.adjustment;

  /// Whether this counts as spending or income. Moving money between own
  /// accounts and correcting a balance are neither. Transfers still count
  /// toward an account's monthly limit; corrections don't.
  bool get isSpendOrIncome => !isAdjustment && category != 'transfer';
}

/// The two entries of one move between own accounts.
class Transfer {
  final Transaction out;
  final Transaction into;
  const Transfer(this.out, this.into);

  /// The database doesn't link them, but both are saved from one line, so
  /// they share the amount, the exact time and the typed text. Anything less
  /// certain stays as two entries.
  static Transfer? of(Transaction a, Transaction b) {
    final match = a.category == 'transfer' &&
        b.category == 'transfer' &&
        a.direction != b.direction &&
        a.amount == b.amount &&
        a.occurredAt == b.occurredAt &&
        a.merchantRaw == b.merchantRaw &&
        a.accountId != b.accountId;
    if (!match) return null;
    return a.isCredit ? Transfer(b, a) : Transfer(a, b);
  }
}

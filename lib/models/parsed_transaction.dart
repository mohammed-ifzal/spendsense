import 'transaction.dart';

/// One parsed entry from a natural-language description:
/// `amount` is the REAL money that moved (the full bill when the user
/// fronted a shared one), `ownShare` is the user's personal portion for
/// splits. Nullable amounts stay blank in the form rather than guessed.
class ParsedTransaction {
  final double? amount; // real money moved (bank-true)
  final TxDirection direction;
  final String? accountName; // an account's stable key
  final String? category;
  final String? note;
  final bool isSplit;
  final double? ownShare; // user's personal share when split
  final int? splitCount;
  final DateTime? occurredOn; // null = today
  final String confidence; // 'high' | 'medium' | 'low'

  const ParsedTransaction({
    this.amount,
    required this.direction,
    this.accountName,
    this.category,
    this.note,
    this.isSplit = false,
    this.ownShare,
    this.splitCount,
    this.occurredOn,
    this.confidence = 'low',
  });

  bool get isLowConfidence => confidence == 'low';

  factory ParsedTransaction.fromJson(Map<String, dynamic> json) {
    final amount = (json['amount'] as num?)?.toDouble();
    final ownShare = (json['own_share'] as num?)?.toDouble();
    DateTime? occurredOn;
    final rawDate = json['occurred_on'] as String?;
    if (rawDate != null) {
      occurredOn = DateTime.tryParse(rawDate);
    }
    return ParsedTransaction(
      amount: (amount != null && amount > 0) ? amount : null,
      direction: json['direction'] == 'credit'
          ? TxDirection.credit
          : TxDirection.debit,
      accountName: json['account'] as String?,
      category: json['category'] as String?,
      note: json['note'] as String?,
      isSplit: json['is_split'] as bool? ?? false,
      ownShare: (ownShare != null && ownShare >= 0) ? ownShare : null,
      splitCount: (json['split_count'] as num?)?.toInt(),
      occurredOn: occurredOn,
      confidence: json['confidence'] as String? ?? 'low',
    );
  }
}

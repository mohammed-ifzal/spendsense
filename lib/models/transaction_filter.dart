/// Ledger search/filter state: dates, account,
/// categories and search text, combinable. Null or empty means "no filter on
/// this dimension".
class TransactionFilter {
  final DateTime? dateFrom;

  /// Inclusive.
  final DateTime? dateTo;
  final String? accountId;
  final Set<String> categories;

  /// Matched against notes and categories.
  final String query;

  const TransactionFilter({
    this.dateFrom,
    this.dateTo,
    this.accountId,
    this.categories = const {},
    this.query = '',
  });

  bool get hasDates => dateFrom != null || dateTo != null;

  bool get isEmpty =>
      !hasDates && accountId == null && categories.isEmpty && query.isEmpty;

  TransactionFilter copyWith({
    DateTime? dateFrom,
    DateTime? dateTo,
    bool clearDates = false,
    String? accountId,
    bool clearAccount = false,
    Set<String>? categories,
    String? query,
  }) =>
      TransactionFilter(
        dateFrom: clearDates ? null : (dateFrom ?? this.dateFrom),
        dateTo: clearDates ? null : (dateTo ?? this.dateTo),
        accountId: clearAccount ? null : (accountId ?? this.accountId),
        categories: categories ?? this.categories,
        query: query ?? this.query,
      );
}

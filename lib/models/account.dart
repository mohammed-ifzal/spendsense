class Account {
  final String id;
  final String userId;
  final String name; // stable key, see kDefaultAccounts
  final String displayName; // user-editable
  final String? icon; // key into kAccountIcons; null = default for `name`
  final double startingBalance;
  final double? monthlyLimit;
  final DateTime? createdAt;

  const Account({
    required this.id,
    required this.userId,
    required this.name,
    required this.displayName,
    this.icon,
    this.startingBalance = 0,
    this.monthlyLimit,
    this.createdAt,
  });

  /// The account behind Safe to spend. 'daily' is its older key.
  bool get isSpending => name == 'spending' || name == 'daily';

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        name: json['name'] as String,
        displayName: json['display_name'] as String,
        icon: json['icon'] as String?,
        startingBalance:
            (json['starting_balance'] as num?)?.toDouble() ?? 0,
        monthlyLimit: (json['monthly_limit'] as num?)?.toDouble(),
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'] as String)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'name': name,
        'display_name': displayName,
        'icon': icon,
        'starting_balance': startingBalance,
        'monthly_limit': monthlyLimit,
      };
}

extension AccountList on Iterable<Account> {
  Account? get spending => where((a) => a.isSpending).firstOrNull;
}

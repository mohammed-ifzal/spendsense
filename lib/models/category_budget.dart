/// Category monthly budget: a per-category target
/// like "food: ₹3,000/month". Progress against it uses own_share spend for
/// splits — it guards personal habits, unlike accounts.monthly_limit which
/// guards account cash flow with full amounts.
class CategoryBudget {
  final String id;
  final String userId;
  final String category;
  final double monthlyAmount;
  final DateTime? createdAt;

  const CategoryBudget({
    required this.id,
    required this.userId,
    required this.category,
    required this.monthlyAmount,
    this.createdAt,
  });

  factory CategoryBudget.fromJson(Map<String, dynamic> json) => CategoryBudget(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        category: json['category'] as String,
        monthlyAmount: (json['monthly_amount'] as num).toDouble(),
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'] as String)
            : null,
      );
}

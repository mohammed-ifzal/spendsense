import 'package:flutter/material.dart';

import '../core/constants.dart';
import 'app_theme.dart';

/// How one category looks everywhere: lists, wheel, budgets, chips.
class CategoryStyle {
  final String key;
  final String label;
  final IconData icon;

  /// Null for the neutral ones (transfer, correction, other, free text).
  final Color? color;

  const CategoryStyle(this.key, this.label, this.icon, [this.color]);

  /// Bars and wheel slices.
  Color get fill => color ?? AppColors.chartLine;

  Color get tileColor =>
      color == null ? AppColors.track : color!.withValues(alpha: 0.2);

  /// The category colour mixed with 38% white.
  Color get iconColor =>
      color == null ? AppColors.muted : Color.lerp(color, Colors.white, 0.38)!;
}

const _income = CategoryStyle(
    'income', 'Income', Icons.payments_outlined, AppColors.catIncome);

/// In this order: the wheel keeps it, and the first eight pass the
/// colour-blind and contrast checks side by side in it.
const _styles = <CategoryStyle>[
  CategoryStyle('education', 'Education', Icons.school_outlined,
      AppColors.catEducation),
  CategoryStyle('food', 'Food', Icons.restaurant_outlined, AppColors.catFood),
  CategoryStyle('tools', 'Tools', Icons.build_outlined, AppColors.catTools),
  CategoryStyle('shopping', 'Shopping', Icons.shopping_bag_outlined,
      AppColors.catShopping),
  CategoryStyle('transport', 'Transport', Icons.directions_subway_outlined,
      AppColors.catTransport),
  CategoryStyle('subscriptions', 'Subscriptions', Icons.subscriptions_outlined,
      AppColors.catSubscriptions),
  CategoryStyle('entertainment', 'Entertainment', Icons.theaters_outlined,
      AppColors.catEntertainment),
  CategoryStyle('health', 'Health', Icons.favorite_outline_rounded,
      AppColors.catHealth),
  CategoryStyle('bills', 'Bills', Icons.receipt_long_outlined,
      AppColors.catBills),
  _income,
  CategoryStyle('transfer', 'Transfer', Icons.swap_horiz_rounded),
  CategoryStyle('adjustment', 'Correction', Icons.tune_rounded),
  CategoryStyle('repayment', 'Repayment', Icons.south_west_rounded),
  CategoryStyle('other', 'Other', Icons.category_outlined),
];

CategoryStyle categoryStyle(String? category) {
  final key = category?.trim().toLowerCase() ?? '';
  if (key.isEmpty) {
    return const CategoryStyle(
        '', 'No category', Icons.category_outlined);
  }
  for (final s in _styles) {
    if (s.key == key) return s;
  }
  if (isIncomeCategory(key)) return _income;
  return CategoryStyle(
      key, key[0].toUpperCase() + key.substring(1), Icons.category_outlined);
}

/// Position on the wheel; free-text categories come last.
int categoryOrder(String? category) {
  final i = _styles.indexWhere((s) => s.key == category?.trim().toLowerCase());
  return i == -1 ? _styles.length : i;
}

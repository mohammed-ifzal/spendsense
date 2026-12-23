import 'package:flutter/material.dart';

import '../../core/spending.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

class PeriodTabs extends StatelessWidget {
  final InsightPeriod selected;
  final ValueChanged<InsightPeriod> onSelect;

  const PeriodTabs(
      {super.key, required this.selected, required this.onSelect});

  static const _labels = {
    InsightPeriod.week: 'Week',
    InsightPeriod.month: 'Month',
    InsightPeriod.quarter: 'Quarter',
    InsightPeriod.year: 'Year',
    InsightPeriod.custom: 'Custom',
  };

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.line))),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final e in _labels.entries)
                Flexible(child: _tab(e.key, e.value)),
            ],
          ),
        ),
      );

  Widget _tab(InsightPeriod period, String label) {
    final on = period == selected;
    return Pressable(
      onTap: () => onSelect(period),
      selected: on,
      child: Container(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
                width: 2,
                color: on
                    ? AppColors.accent
                    : AppColors.accent.withValues(alpha: 0)),
          ),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: on ? AppText.link : AppText.support),
          ),
        ),
      ),
    );
  }
}

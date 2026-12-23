import 'package:flutter/material.dart';

import '../../core/app_events.dart';
import '../../services/widget_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

/// Every home-screen widget with its picture. Tapping one asks Android to
/// place it.
class WidgetsScreen extends StatelessWidget {
  const WidgetsScreen({super.key});

  Future<void> _add(HomeWidgetKind kind) async {
    if (await WidgetService.instance.add(kind)) return;
    showMessage('Press and hold your home screen, choose Widgets, then '
        'SpendSense.');
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'Home-screen widgets',
        children: [
          const SizedBox(height: 8),
          Text(
            'Tap one to add it. You can add as many as you like, and resize '
            'them on the home screen.',
            style: AppText.body.copyWith(color: AppColors.muted),
          ),
          for (final kind in HomeWidgetKind.values) ...[
            const SizedBox(height: 24),
            Pressable(
              onTap: () => _add(kind),
              label: 'Add the ${kind.label} widget',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 172),
                    child: Image.asset(kind.image, excludeFromSemantics: true),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                          child: Text(kind.label, style: AppText.bodyStrong)),
                      Text('Add',
                          style: AppText.support.copyWith(
                              color: AppColors.accent,
                              fontWeight: FontWeight.w500)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      );
}

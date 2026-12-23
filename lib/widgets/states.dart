import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'buttons.dart';
import 'motion.dart';
import 'rows.dart';

/// Wrap every loading placeholder on a screen in one of these.
class Loading extends StatelessWidget {
  final Widget child;
  const Loading({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      Semantics(
          label: 'Loading',
          excludeSemantics: true,
          child: Breathe(child: child));
}

class Skeleton extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const Skeleton({super.key, this.width, required this.height, this.radius = 6});

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.skeleton,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// The shape of a [ListRow].
class SkeletonRow extends StatelessWidget {
  const SkeletonRow({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
        height: 64,
        child: Row(
          children: [
            Skeleton(width: 40, height: 40, radius: AppRadius.control),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(width: 120, height: 14),
                  SizedBox(height: 8),
                  Skeleton(width: 84, height: 11),
                ],
              ),
            ),
            Skeleton(width: 72, height: 14),
          ],
        ),
      );
}

/// Label plus the blocks of a [HeroBlock].
class SkeletonHero extends StatelessWidget {
  final String label;
  final double width;
  final int lines;
  const SkeletonHero(this.label, {super.key, this.width = 196, this.lines = 2});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.body),
          const SizedBox(height: 14),
          Skeleton(width: width, height: 46, radius: 10),
          const SizedBox(height: 18),
          const Skeleton(width: 290, height: 13),
          if (lines > 1) ...[
            const SizedBox(height: 9),
            const Skeleton(width: 180, height: 13),
          ],
        ],
      );
}

/// A card of [rows] loading rows.
class SkeletonCard extends StatelessWidget {
  final int rows;
  const SkeletonCard({super.key, this.rows = 3});

  @override
  Widget build(BuildContext context) => AppCard(
      children: [for (var i = 0; i < rows; i++) const SkeletonRow()]);
}

/// "Couldn't load your balances", with Try again. Only when there is nothing
/// older to show; otherwise keep the old data and use showMessage.
class ErrorState extends StatelessWidget {
  /// "your balances", "who owes what".
  final String what;
  final VoidCallback onRetry;
  const ErrorState({super.key, required this.what, required this.onRetry});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 72),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_outlined,
                size: 32, color: AppColors.muted),
            const SizedBox(height: 16),
            Text('Couldn’t load $what',
                textAlign: TextAlign.center, style: AppText.section),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 290),
              child: Text(
                'Check your connection, then try again. Nothing you saved is lost.',
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: AppColors.muted),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
                width: 180, child: OutlineButton('Try again', onTap: onRetry)),
          ],
        ),
      );
}

/// Heading, one sentence and one button, centred.
class EmptyState extends StatelessWidget {
  final String title;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(title, textAlign: TextAlign.center, style: AppText.section),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 290),
            child: Text(message,
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: AppColors.muted)),
          ),
          if (action != null) ...[
            const SizedBox(height: 20),
            SizedBox(
                width: 220, child: PrimaryButton(action!, onTap: onAction)),
          ],
        ],
      );
}

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'buttons.dart';
import 'motion.dart';

/// Bottom sheet with a handle and a serif title. [builder] gives the content
/// below the title; it scrolls and stays above the keyboard.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) =>
    showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      elevation: 0,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.scrim,
      sheetAnimationStyle: Motion.on(context)
          ? AnimationStyle(
              duration: Motion.draw,
              reverseDuration: Motion.quick,
              curve: Motion.sheet,
              reverseCurve: Curves.easeOut,
            )
          : AnimationStyle.noAnimation,
      builder: (ctx) {
        final sheet =
            _Sheet(title: title, child: Builder(builder: builder));
        return Motion.on(context) ? sheet : NoMotion(child: sheet);
      },
    );

class _Sheet extends StatelessWidget {
  final String title;
  final Widget child;
  const _Sheet({required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: AppSurface.cardGradient,
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
          ),
          foregroundDecoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.edge)),
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.edge,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Semantics(
                      header: true,
                      child: Text(title, style: AppText.titleSmall)),
                  const SizedBox(height: 16),
                  child,
                ],
              ),
            ),
          ),
        ),
      );
}

/// Asks before something that can't simply be undone. True only on [action].
Future<bool> confirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  String cancel = 'Cancel',
}) async =>
    await showAppSheet<bool>(
      context,
      title: title,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: AppText.support),
          const SizedBox(height: 20),
          ButtonPair(
            OutlineButton(cancel, onTap: () => Navigator.pop(ctx, false)),
            PrimaryButton(action, onTap: () => Navigator.pop(ctx, true)),
          ),
        ],
      ),
    ) ??
    false;

/// Picks one of [options] (value -> label); null when dismissed.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  T? selected,
  Widget Function(T value)? leading,
}) =>
    showAppSheet<T>(
      context,
      title: title,
      builder: (ctx) => Column(
        children: [
          for (final e in options.entries)
            Pressable(
              onTap: () => Navigator.pop(ctx, e.key),
              selected: e.key == selected,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading(e.key),
                      const SizedBox(width: 12),
                    ],
                    Expanded(child: Text(e.value, style: AppText.bodyStrong)),
                    if (e.key == selected)
                      const Icon(Icons.check_rounded,
                          size: 22, color: AppColors.accent),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

/// The date picker, in the app's colours.
Future<DateTime?> pickDate(
  BuildContext context, {
  required DateTime initial,
  DateTime? first,
  DateTime? last,
}) =>
    showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first ?? DateTime(2020),
      lastDate: last ?? DateTime.now().add(const Duration(days: 1)),
    );

Future<DateTimeRange?> pickDateRange(BuildContext context,
        {DateTimeRange? initial}) =>
    showDateRangePicker(
      context: context,
      initialDateRange: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

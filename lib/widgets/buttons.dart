import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'motion.dart';

/// The one tap surface behind cards, rows, chips and buttons. Null [onTap]
/// makes it inert.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? label;
  final bool? selected;
  final bool isButton;

  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.label,
    this.selected,
    this.isButton = true,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  final _pressed = ValueNotifier(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Same tree either way, so a button that turns off mid-tap keeps its
    // state.
    final active = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      button: active && widget.isButton,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior:
            active ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onTapDown: active ? (_) => _pressed.value = true : null,
        onTapUp: active ? (_) => _pressed.value = false : null,
        onTapCancel: active ? () => _pressed.value = false : null,
        child: PressScale(pressed: _pressed, child: widget.child),
      ),
    );
  }
}

/// Filled in the accent. Full width of its parent; put two in a Row with
/// [ButtonPair].
class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  /// Shows a small spinner and ignores taps.
  final bool busy;

  /// Shows a check: just saved, about to close.
  final bool done;

  const PrimaryButton(this.label,
      {super.key,
      required this.onTap,
      this.icon,
      this.busy = false,
      this.done = false});

  @override
  Widget build(BuildContext context) => _ButtonBody(
        label: label,
        onTap: onTap,
        icon: icon,
        busy: busy,
        done: done,
        color: AppColors.onAccent,
        style: AppText.button,
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      );
}

class OutlineButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;

  const OutlineButton(this.label,
      {super.key, required this.onTap, this.icon, this.busy = false});

  @override
  Widget build(BuildContext context) => _ButtonBody(
        label: label,
        onTap: onTap,
        icon: icon,
        busy: busy,
        color: AppColors.text,
        style: AppText.link,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.edge),
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      );
}

class _ButtonBody extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final bool done;
  final Color color;
  final TextStyle style;
  final BoxDecoration decoration;

  const _ButtonBody({
    required this.label,
    required this.onTap,
    required this.icon,
    required this.busy,
    this.done = false,
    required this.color,
    required this.style,
    required this.decoration,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy && !done;
    return Semantics(
      enabled: enabled,
      button: true,
      child: Pressable(
        onTap: enabled ? onTap : null,
        isButton: false,
        child: Opacity(
          opacity: onTap == null && !busy && !done ? 0.4 : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.all(8),
            decoration: decoration,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (done)
                  Icon(Icons.check_rounded,
                      size: 24, color: color, semanticLabel: 'Saved')
                else if (busy)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: color),
                  )
                else ...[
                  if (icon != null) ...[
                    Icon(icon, size: 22, color: color),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: style.copyWith(color: color)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two buttons side by side, 12 apart: the lesser one first.
class ButtonPair extends StatelessWidget {
  final Widget first;
  final Widget second;
  const ButtonPair(this.first, this.second, {super.key});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: first),
          const SizedBox(width: 12),
          Expanded(child: second),
        ],
      );
}

/// Accent text with a 48dp tap area. [muted] for the quiet ones.
class TextLink extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool chevron;
  final bool muted;

  /// Short words sit at the right of the tap area.
  final bool alignEnd;

  const TextLink(this.label,
      {super.key,
      required this.onTap,
      this.chevron = false,
      this.muted = false,
      this.alignEnd = false});

  @override
  Widget build(BuildContext context) {
    final color = muted ? AppColors.muted : AppColors.accent;
    return Pressable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment:
              alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            Flexible(
                child: Text(label, style: AppText.link.copyWith(color: color))),
            if (chevron) ...[
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 18, color: color),
            ],
          ],
        ),
      ),
    );
  }
}

/// 48dp icon button with a spoken [label].
class AppIconButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final double size;

  const AppIconButton(this.icon,
      {super.key,
      required this.label,
      required this.onTap,
      this.color = AppColors.text,
      this.size = 24});

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        label: label,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, size: size, color: color, semanticLabel: label),
        ),
      );
}

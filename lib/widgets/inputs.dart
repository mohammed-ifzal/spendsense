import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../theme/app_theme.dart';
import 'buttons.dart';

/// Small label above any input.
class Field extends StatelessWidget {
  final String label;
  final Widget child;
  final String? support;

  const Field(this.label, {super.key, required this.child, this.support});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: AppText.small),
          const SizedBox(height: 6),
          child,
          if (support != null) ...[
            const SizedBox(height: 6),
            Text(support!, style: AppText.small),
          ],
        ],
      );
}

/// 52dp text input. [label] sits above it; [error] below with an icon.
class AppTextField extends StatelessWidget {
  final String? label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final String? error;
  final String? support;

  /// ₹ in front, number keyboard, digits only.
  final bool isMoney;
  final bool obscure;
  final bool autofocus;
  final bool readOnly;
  final IconData? icon;
  final Widget? trailing;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization capitalization;
  final Iterable<String>? autofillHints;
  final int maxLines;
  final int? minLines;
  final TextAlign textAlign;
  final TextStyle style;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const AppTextField({
    super.key,
    this.label,
    this.controller,
    this.focusNode,
    this.hint,
    this.error,
    this.support,
    this.isMoney = false,
    this.obscure = false,
    this.autofocus = false,
    this.readOnly = false,
    this.icon,
    this.trailing,
    this.keyboardType,
    this.textInputAction,
    this.capitalization = TextCapitalization.none,
    this.autofillHints,
    this.maxLines = 1,
    this.minLines,
    this.textAlign = TextAlign.start,
    this.style = AppText.body,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      readOnly: readOnly,
      obscureText: obscure,
      autocorrect: !obscure,
      enableSuggestions: !obscure,
      maxLines: maxLines,
      minLines: minLines,
      textAlign: textAlign,
      textInputAction: textInputAction,
      textCapitalization: capitalization,
      autofillHints: autofillHints,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      keyboardType: isMoney
          ? const TextInputType.numberWithOptions(decimal: true)
          : keyboardType,
      inputFormatters: isMoney
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]'))]
          : null,
      style: style,
      decoration: InputDecoration(
        hintText: hint,
        prefixText: isMoney ? kRupeeSymbol : null,
        prefixStyle: style,
        prefixIcon: icon == null
            ? null
            : Icon(icon, size: 22, color: AppColors.muted),
        suffixIcon: trailing,
      ),
    );
    final below = [
      if (error != null) ...[const SizedBox(height: 8), InlineNote(error!)],
      if (support != null) ...[
        const SizedBox(height: 6),
        Text(support!, style: AppText.small),
      ],
    ];
    if (label == null && below.isEmpty) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: AppText.small),
          const SizedBox(height: 6),
        ],
        Semantics(label: label, child: field),
        ...below,
      ],
    );
  }
}

/// Icon and words under an input. Errors stay in the text colour; [ok] is the
/// mint check.
class InlineNote extends StatelessWidget {
  final String text;
  final bool ok;
  const InlineNote(this.text, {super.key, this.ok = false});

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.income : AppColors.text;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(ok ? Icons.check_rounded : Icons.error_outline_rounded,
                size: 16, color: color),
          ),
          const SizedBox(width: 6),
          Expanded(
              child: Text(text, style: AppText.small.copyWith(color: color))),
        ],
      ),
    );
  }
}

/// Looks like an input, opens a picker.
class PickerBox extends StatelessWidget {
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final bool placeholder;

  const PickerBox(this.value,
      {super.key,
      this.icon = Icons.expand_more_rounded,
      required this.onTap,
      this.placeholder = false});

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.card1,
            border: Border.all(color: AppColors.line),
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: placeholder
                        ? AppText.body.copyWith(color: AppColors.muted)
                        : AppText.body),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 20, color: AppColors.muted),
            ],
          ),
        ),
      );
}

/// Drawn 38 high with a 48dp tap area.
class AppChip extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  /// Needed when there is no [label].
  final String? semanticLabel;

  const AppChip(this.label,
      {super.key,
      this.icon,
      this.selected = false,
      required this.onTap,
      this.semanticLabel});

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accent : AppColors.text;
    return Pressable(
      onTap: onTap,
      selected: selected,
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 38, minWidth: 38),
            padding: EdgeInsets.symmetric(
                horizontal: label == null ? 9 : 12, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.card1,
              border: Border.all(
                  color: selected ? AppColors.accent : AppColors.line),
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) Icon(icon, size: 18, color: color),
                if (icon != null && label != null) const SizedBox(width: 6),
                if (label != null)
                  Flexible(
                    // As wide as when selected, so picking one never pushes
                    // the others to another line.
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        ExcludeSemantics(
                          excluding: !selected,
                          child: Opacity(
                            opacity: selected ? 1 : 0,
                            child: Text(label!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.link),
                          ),
                        ),
                        if (!selected)
                          Text(label!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.support.copyWith(color: color)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chips that wrap, 8 apart; their 48dp tap areas give the row spacing.
class ChipWrap extends StatelessWidget {
  final List<Widget> children;
  const ChipWrap({super.key, required this.children});

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: children);
}

/// Two or more options in one bordered bar.
class SegmentedToggle<T> extends StatelessWidget {
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T>? onChanged;

  const SegmentedToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.card2,
          border: Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          children: [
            for (final e in options.entries)
              Expanded(
                child: Pressable(
                  onTap: onChanged == null ? null : () => onChanged!(e.key),
                  selected: e.key == selected,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.center,
                    decoration: e.key == selected
                        ? BoxDecoration(
                            color: AppColors.raised,
                            borderRadius: BorderRadius.circular(AppRadius.cell),
                          )
                        : null,
                    child: Text(e.value,
                        style: e.key == selected
                            ? AppText.link.copyWith(color: AppColors.text)
                            : AppText.support),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// A row with a switch; the whole row toggles.
class SwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const SwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          toggled: value,
          child: Pressable(
            onTap: onChanged == null ? null : () => onChanged!(!value),
            isButton: false,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title, style: AppText.bodyStrong),
                          Text(subtitle, style: AppText.small),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    AppSwitch(value),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Only the drawing; [SwitchRow] handles the tap.
class AppSwitch extends StatelessWidget {
  final bool on;
  const AppSwitch(this.on, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 28,
        padding: const EdgeInsets.all(4),
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        decoration: BoxDecoration(
          color: on ? AppColors.accent : AppColors.raised,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? AppColors.onAccent : AppColors.muted,
          ),
        ),
      );
}

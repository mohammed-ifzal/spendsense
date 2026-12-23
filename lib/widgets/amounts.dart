import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../core/format.dart';
import '../core/money.dart';
import '../theme/app_theme.dart';
import 'buttons.dart';
import 'motion.dart';

/// The one main amount on a screen: ₹ and paise small and muted, whole rupees
/// large. [small] is the 40dp version for the wheel.
class HeroAmount extends StatelessWidget {
  final int paise;
  final bool small;

  /// Shows a minus even for a positive [paise] (money out).
  final bool minus;

  const HeroAmount(this.paise,
      {super.key, this.small = false, this.minus = false});

  @override
  Widget build(BuildContext context) {
    final base = small ? AppText.heroSmall : AppText.hero;
    final side = heroSideStyle(base);
    final (whole, part) = splitMoney(paise);
    final sign = minus || paise < 0 ? '−' : '';
    return Semantics(
      label: '$sign${money(paise.abs())}',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text('$sign$kRupeeSymbol', style: side),
            SizedBox(width: small ? 3 : 4),
            RollingText(whole, style: base),
            RollingText('.$part', style: side),
          ],
        ),
      ),
    );
  }
}

/// ₹ and paise next to a hero amount: 47% size, muted.
TextStyle heroSideStyle(TextStyle base) => base.copyWith(
      fontSize: base.fontSize! * 0.47,
      height: 1,
      letterSpacing: 0,
      color: AppColors.muted,
    );

/// A hero amount you can type into. Shows ₹500.00 and a pencil; tapping it (or
/// [autofocus]) turns it into a number field of the same size. The controller
/// holds plain text for [paiseFromText].
class HeroAmountField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final String label;

  const HeroAmountField({
    super.key,
    required this.controller,
    this.focusNode,
    this.autofocus = false,
    this.readOnly = false,
    this.onChanged,
    this.label = 'Amount',
  });

  @override
  State<HeroAmountField> createState() => _HeroAmountFieldState();
}

class _HeroAmountFieldState extends State<HeroAmountField> {
  FocusNode? _own;
  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    widget.controller.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final paise = paiseFromText(widget.controller.text);
    final showField = !widget.readOnly && (_focus.hasFocus || paise == null);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 100),
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          // Kept in the tree while hidden so a tap can focus it at once.
          Visibility(
            visible: showField,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            // The pencil focuses it while it is still hidden.
            maintainFocusability: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(kRupeeSymbol, style: heroSideStyle(AppText.hero)),
                const SizedBox(width: 4),
                Expanded(
                  child: Semantics(
                    label: widget.label,
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      autofocus: widget.autofocus && !widget.readOnly,
                      readOnly: widget.readOnly,
                      onChanged: widget.onChanged,
                      onTapOutside: (_) => _focus.unfocus(),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      style: AppText.hero,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        contentPadding: EdgeInsets.zero,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: '0',
                        hintStyle:
                            AppText.hero.copyWith(color: AppColors.muted),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!showField)
            Pressable(
              onTap: widget.readOnly
                  ? null
                  : () {
                      _focus.requestFocus();
                      widget.controller.selection = TextSelection(
                          baseOffset: 0,
                          extentOffset: widget.controller.text.length);
                    },
              label: '${widget.label}, ${money(paise ?? 0)}, edit',
              child: Row(
                children: [
                  Flexible(child: HeroAmount(paise ?? 0)),
                  if (!widget.readOnly) ...[
                    const SizedBox(width: 14),
                    const Icon(Icons.edit_outlined,
                        size: 20, color: AppColors.muted),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Label, hero amount and explanation at the top of a tab.
class HeroBlock extends StatelessWidget {
  final String label;
  final int paise;
  final String? support;

  /// Below the explanation: a link, a balance bar.
  final Widget? child;

  const HeroBlock({
    super.key,
    required this.label,
    required this.paise,
    this.support,
    this.child,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.body),
          const SizedBox(height: 2),
          HeroAmount(paise),
          const SizedBox(height: 12),
          if (support != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 330),
              child: Text(support!, style: AppText.support),
            ),
          ?child,
        ],
      );
}

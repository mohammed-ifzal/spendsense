import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants.dart';
import '../../theme/app_theme.dart';
import '../../theme/categories.dart';
import '../../widgets/widgets.dart';

/// Saved: a haptic and a moment with the check, then close.
Future<void> savedPause() async {
  HapticFeedback.mediumImpact();
  await Future<void>.delayed(const Duration(milliseconds: 200));
}

/// Every category, plus typing a new one. '' clears it; null = dismissed.
Future<String?> pickCategory(BuildContext context, {String? selected}) async {
  const typeOwn = '\u0000own', none = '';
  final current = selected?.trim().toLowerCase() ?? '';
  final picked = await pickOption<String>(
    context,
    title: 'Category',
    selected: current,
    options: {
      for (final c in kCategories) c: categoryStyle(c).label,
      if (current.isNotEmpty && !kCategories.contains(current))
        current: categoryStyle(current).label,
      typeOwn: 'Type a new one',
      none: 'No category',
    },
    leading: (c) => c == typeOwn
        ? const IconTile(Icons.add_rounded)
        : CategoryTile(c),
  );
  if (picked != typeOwn || !context.mounted) return picked;
  final typed = await askText(context,
      title: 'New category', label: 'Name', action: 'Use it');
  return typed?.toLowerCase();
}

/// One line of text; null when dismissed or left empty.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String action = 'Done',
  bool allowEmpty = false,
  TextCapitalization capitalization = TextCapitalization.sentences,
}) =>
    showAppSheet<String>(
      context,
      title: title,
      builder: (_) => _TextSheet(
        label: label,
        initial: initial,
        action: action,
        allowEmpty: allowEmpty,
        capitalization: capitalization,
      ),
    );

class _TextSheet extends StatefulWidget {
  final String label;
  final String initial;
  final String action;
  final bool allowEmpty;
  final TextCapitalization capitalization;

  const _TextSheet({
    required this.label,
    required this.initial,
    required this.action,
    required this.allowEmpty,
    required this.capitalization,
  });

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final value = _text.text.trim();
    if (value.isEmpty && !widget.allowEmpty) return;
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: widget.label,
            controller: _text,
            autofocus: true,
            capitalization: widget.capitalization,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _done(),
          ),
          const SizedBox(height: 20),
          PrimaryButton(widget.action, onTap: _done),
        ],
      );
}

/// Chips for everyone known, plus a box for a new name. Changes apply at
/// once through [onToggle].
class PeopleSheet extends StatefulWidget {
  final List<String> known;
  final bool Function(String name) isPicked;
  final ValueChanged<String> onToggle;

  const PeopleSheet({
    super.key,
    required this.known,
    required this.isPicked,
    required this.onToggle,
  });

  @override
  State<PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<PeopleSheet> {
  final _name = TextEditingController();
  final _focus = FocusNode();
  late final _names = [...widget.known];

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    if (!widget.isPicked(name)) widget.onToggle(name);
    setState(() {
      if (!_names.any((n) => n.toLowerCase() == name.toLowerCase())) {
        _names.add(name);
      }
      _name.clear();
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_names.isNotEmpty) ...[
            ChipWrap(children: [
              for (final n in _names)
                AppChip(n,
                    selected: widget.isPicked(n),
                    onTap: () => setState(() => widget.onToggle(n))),
            ]),
            const SizedBox(height: 12),
          ],
          AppTextField(
            label: 'Someone new',
            hint: 'Name',
            controller: _name,
            focusNode: _focus,
            autofocus: _names.isEmpty,
            capitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _add(),
            trailing: AppIconButton(Icons.add_rounded,
                label: 'Add this person',
                color: AppColors.accent,
                onTap: _add),
          ),
          const SizedBox(height: 20),
          PrimaryButton('Done', onTap: () {
            _add();
            Navigator.pop(context);
          }),
        ],
      );
}

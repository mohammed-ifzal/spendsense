import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/messages.dart';
import '../../models/account.dart';
import '../../services/export_service.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';

Future<void> showExportSheet(BuildContext context) => showAppSheet<void>(
      context,
      title: 'Export entries',
      builder: (_) => const _ExportForm(),
    );

enum _Dates { thisMonth, lastMonth, thisYear, picked }

class _ExportForm extends StatefulWidget {
  const _ExportForm();

  @override
  State<_ExportForm> createState() => _ExportFormState();
}

class _ExportFormState extends State<_ExportForm> {
  _Dates _dates = _Dates.thisMonth;
  DateTimeRange? _picked;
  List<Account> _accounts = SupabaseService.instance.lastAccounts;
  late final Set<String> _chosen = {for (final a in _accounts) a.id};
  bool _busy = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    if (_accounts.isEmpty) _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    try {
      final accounts = await SupabaseService.instance
          .getAccounts()
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _chosen.addAll(accounts.map((a) => a.id));
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => _note = 'Couldn’t load your accounts: ${friendlyError(e)}');
      }
    }
  }

  /// Start, and the day after the last one.
  (DateTime, DateTime) get _range {
    final now = DateTime.now();
    switch (_dates) {
      case _Dates.thisMonth:
        return (
          DateTime(now.year, now.month),
          DateTime(now.year, now.month + 1)
        );
      case _Dates.lastMonth:
        return (
          DateTime(now.year, now.month - 1),
          DateTime(now.year, now.month)
        );
      case _Dates.thisYear:
        return (DateTime(now.year), DateTime(now.year + 1));
      case _Dates.picked:
        final end = _picked!.end;
        return (
          dateOnly(_picked!.start),
          DateTime(end.year, end.month, end.day + 1)
        );
    }
  }

  void _choose(_Dates dates) => setState(() {
        _dates = dates;
        _note = null;
      });

  Future<void> _pickRange() async {
    final picked = await pickDateRange(context, initial: _picked);
    if (picked == null || !mounted) return;
    _picked = picked;
    _choose(_Dates.picked);
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final (start, end) = _range;
      final shared = await exportEntries(
        start: start,
        end: end,
        accounts: [
          for (final a in _accounts)
            if (_chosen.contains(a.id)) a,
        ],
      );
      if (!mounted) return;
      if (shared) {
        Navigator.pop(context);
      } else {
        setState(() {
          _busy = false;
          _note = 'No entries in those dates for those accounts.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _note = 'Couldn’t create the file: ${friendlyError(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Field(
            'Dates',
            child: ChipWrap(children: [
              for (final (dates, label) in const [
                (_Dates.thisMonth, 'This month'),
                (_Dates.lastMonth, 'Last month'),
                (_Dates.thisYear, 'This year'),
              ])
                AppChip(label,
                    selected: _dates == dates, onTap: () => _choose(dates)),
              AppChip('Pick dates',
                  selected: _dates == _Dates.picked, onTap: _pickRange),
            ]),
          ),
          if (_dates == _Dates.picked)
            Text('${dayMonth(_picked!.start)} to ${dayMonth(_picked!.end)}',
                style: AppText.small),
          const SizedBox(height: 15),
          Field(
            'Accounts',
            child: ChipWrap(children: [
              for (final a in _accounts)
                AppChip(a.displayName,
                    selected: _chosen.contains(a.id),
                    onTap: () => setState(() {
                          _chosen.contains(a.id)
                              ? _chosen.remove(a.id)
                              : _chosen.add(a.id);
                          _note = null;
                        })),
            ]),
          ),
          const SizedBox(height: 15),
          const Text(
            'Includes date, account, amount, your share, category and note. '
            'You choose where to send the file.',
            style: AppText.support,
          ),
          if (_note != null) ...[
            const SizedBox(height: 12),
            InlineNote(_note!),
          ],
          const SizedBox(height: 20),
          ButtonPair(
            OutlineButton('Cancel', onTap: () => Navigator.pop(context)),
            PrimaryButton('Create file',
                onTap: _chosen.isEmpty ? null : _create, busy: _busy),
          ),
        ],
      );
}

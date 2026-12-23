import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'advisor_text.dart';

/// An answer as plain text on the page, with tables as cards.
class AnswerView extends StatelessWidget {
  final String text;
  const AnswerView(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final blocks = parseAnswer(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, block) in blocks.indexed) ...[
          if (i > 0) SizedBox(height: _gap(blocks[i - 1], block)),
          switch (block) {
            Heading(:final runs) => Semantics(
                header: true, child: _Runs(runs, style: AppText.section)),
            Paragraph(:final runs) => _Runs(runs),
            ListItem(:final marker, :final runs) => _Item(marker, runs),
            TableBlock() => _Table(block),
          },
        ],
      ],
    );
  }

  static double _gap(AnswerBlock above, AnswerBlock below) {
    if (above is TableBlock || below is TableBlock) return 14;
    if (below is Heading) return 16;
    if (above is ListItem && below is ListItem) return 4;
    return 8;
  }
}

class _Runs extends StatelessWidget {
  final Runs runs;
  final TextStyle style;
  final TextAlign? align;
  const _Runs(this.runs, {this.style = AppText.body, this.align});

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          for (final r in runs)
            TextSpan(
                text: r.text, style: r.bold ? AppText.bodyStrong : null),
        ]),
        style: style,
        textAlign: align,
      );
}

class _Item extends StatelessWidget {
  final String marker;
  final Runs runs;
  const _Item(this.marker, this.runs);

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 20),
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(marker,
                  style: AppText.body.copyWith(color: AppColors.muted)),
            ),
          ),
          Expanded(child: _Runs(runs)),
        ],
      );
}

/// Two columns read as label and value; wider tables list each row's cells.
class _Table extends StatelessWidget {
  final TableBlock table;
  const _Table(this.table);

  @override
  Widget build(BuildContext context) {
    final rows = [
      if (table.header.isNotEmpty) table.header,
      ...table.rows,
    ];
    return AppCard(children: [
      for (final (i, cells) in rows.indexed)
        cells.length == 2
            ? _Pair(cells[0], cells[1],
                heading: i == 0 && table.header.isNotEmpty)
            : _Cells(cells, heading: i == 0 && table.header.isNotEmpty),
    ]);
  }
}

class _Pair extends StatelessWidget {
  final Runs label;
  final Runs value;
  final bool heading;
  const _Pair(this.label, this.value, {required this.heading});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                Expanded(
                  child: _Runs(label,
                      style: heading
                          ? AppText.small
                          : AppText.body.copyWith(color: AppColors.muted)),
                ),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                  child: _Runs(value,
                      style: heading ? AppText.small : AppText.bodyStrong,
                      align: TextAlign.right),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Cells extends StatelessWidget {
  final List<Runs> cells;
  final bool heading;
  const _Cells(this.cells, {required this.heading});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              for (final (i, cell) in cells.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _Runs(cell,
                      style: heading ? AppText.small : AppText.body,
                      align: i == 0 ? null : TextAlign.right),
                ),
              ],
            ],
          ),
        ),
      );
}

import 'package:finance_tracker/screens/advisor/advisor_text.dart';
import 'package:finance_tracker/screens/advisor/checked_line.dart';
import 'package:flutter_test/flutter_test.dart';

String _plain(List<TextRun> runs) => runs.map((r) => r.text).join();

/// Everything that would reach the screen.
String _shown(String source) => parseAnswer(source)
    .map((b) => switch (b) {
          Heading(:final runs) => _plain(runs),
          Paragraph(:final runs) => _plain(runs),
          ListItem(:final marker, :final runs) => '$marker ${_plain(runs)}',
          TableBlock(:final header, :final rows) => [
              if (header.isNotEmpty) header.map(_plain).join(' / '),
              for (final r in rows) r.map(_plain).join(' / '),
            ].join('\n'),
        })
    .join('\n');

void main() {
  test('bold and paragraphs', () {
    final blocks = parseAnswer('**Yes.**\n\nDaily has **₹10** left.');
    expect(blocks, hasLength(2));
    expect((blocks[0] as Paragraph).runs, const [TextRun('Yes.', bold: true)]);
    expect((blocks[1] as Paragraph).runs, const [
      TextRun('Daily has '),
      TextRun('₹10', bold: true),
      TextRun(' left.'),
    ]);
  });

  test('bullet and numbered lists', () {
    expect(_shown('- one\n* two\n\n1. first\n2) second'),
        '• one\n• two\n1. first\n2. second');
  });

  test('headings', () {
    final blocks = parseAnswer('## This month ##\ntext');
    expect(blocks.first, isA<Heading>());
    expect(_shown('## This month ##\ntext'), 'This month\ntext');
  });

  test('two-column table with a blank header', () {
    final table = parseAnswer(
            '| | |\n|---|---|\n| Safe now | ₹1 a day |\n| After | **₹2** |')
        .single as TableBlock;
    expect(table.header, isEmpty);
    expect(table.rows, hasLength(2));
    expect(table.rows[1][1], const [TextRun('₹2', bold: true)]);
  });

  test('wider tables, with and without outer pipes', () {
    final table = parseAnswer('a | b | c\n--|--|--\n1 | 2 | 3').single
        as TableBlock;
    expect(table.header.map(_plain), ['a', 'b', 'c']);
    expect(table.rows.single.map(_plain), ['1', '2', '3']);
  });

  test('no raw markers reach the screen', () {
    final shown = _shown('# Title\n\n**open bold\n\n*soft* and `code` and '
        '[a link](http://x)\n\n---\n\n> quoted\n\n```\nfenced\n```');
    expect(shown, 'Title\nopen bold\nsoft and code and a link\nquoted\nfenced');
  });

  test('other text is left alone', () {
    const text = 'get_balances is 2 * 3, item #1, 5-6 days';
    expect(_shown(text), text);
    expect(parseAnswer(''), isEmpty);
  });

  test('says what was checked', () {
    Map<String, dynamic> call(String name) => {
          'role': 'assistant',
          'content': [
            {'type': 'tool_use', 'name': name}
          ],
        };
    expect(checkedLine([]), isNull);
    expect(checkedLine([call('get_balances')]), 'Checked your balances');
    expect(
        checkedLine([
          call('get_balances'),
          call('get_recurring'),
          call('get_balances'),
          call('get_budgets'),
        ]),
        'Checked your balances, bills and budgets');
  });
}

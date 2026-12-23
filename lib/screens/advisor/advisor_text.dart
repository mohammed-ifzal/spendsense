/// The light Markdown that answers arrive in, turned into blocks to draw.
/// Anything not recognised stays as plain text.
library;

class TextRun {
  final String text;
  final bool bold;
  const TextRun(this.text, {this.bold = false});

  @override
  bool operator ==(Object other) =>
      other is TextRun && other.text == text && other.bold == bold;

  @override
  int get hashCode => Object.hash(text, bold);

  @override
  String toString() => bold ? '<$text>' : text;
}

typedef Runs = List<TextRun>;

sealed class AnswerBlock {
  const AnswerBlock();
}

class Heading extends AnswerBlock {
  final Runs runs;
  const Heading(this.runs);
}

class Paragraph extends AnswerBlock {
  final Runs runs;
  const Paragraph(this.runs);
}

class ListItem extends AnswerBlock {
  /// "•", or "2." in a numbered list.
  final String marker;
  final Runs runs;
  const ListItem(this.marker, this.runs);
}

class TableBlock extends AnswerBlock {
  /// Empty when the header cells are blank.
  final List<Runs> header;
  final List<List<Runs>> rows;
  const TableBlock(this.header, this.rows);
}

final _heading = RegExp(r'^#{1,6}(\s+|$)');
final _bullet = RegExp(r'^[-*+•]\s+');
final _numbered = RegExp(r'^(\d{1,3})[.)]\s+');
final _rule = RegExp(r'^([-*_])(\s*\1){2,}$');
final _separator = RegExp(r'^\|?(\s*:?-+:?\s*\|)+(\s*:?-+:?\s*)?$');

List<AnswerBlock> parseAnswer(String source) {
  final lines = source.replaceAll('\r', '').split('\n');
  final blocks = <AnswerBlock>[];
  final paragraph = <String>[];

  void flush() {
    if (paragraph.isEmpty) return;
    blocks.add(Paragraph(parseRuns(paragraph.join('\n'))));
    paragraph.clear();
  }

  bool startsTable(int i) {
    final line = lines[i].trim();
    if (line.startsWith('|')) return true;
    if (!line.contains('|') || i + 1 >= lines.length) return false;
    final next = lines[i + 1].trim();
    return next.contains('|') && _separator.hasMatch(next);
  }

  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim();
    if (line.startsWith('>')) line = line.substring(1).trim();
    if (line.isEmpty || line.startsWith('```') || _rule.hasMatch(line)) {
      flush();
    } else if (startsTable(i)) {
      flush();
      final table = <String>[];
      while (i < lines.length && lines[i].contains('|')) {
        table.add(lines[i].trim());
        i++;
      }
      i--;
      final block = _table(table);
      if (block != null) blocks.add(block);
    } else if (_heading.hasMatch(line)) {
      flush();
      final text = line
          .replaceFirst(_heading, '')
          .replaceFirst(RegExp(r'\s+#+$'), '');
      if (text.isNotEmpty) blocks.add(Heading(parseRuns(text)));
    } else if (_bullet.hasMatch(line)) {
      flush();
      blocks.add(ListItem('•', parseRuns(line.replaceFirst(_bullet, ''))));
    } else if (_numbered.firstMatch(line) case final match?) {
      flush();
      blocks.add(ListItem(
          '${match[1]}.', parseRuns(line.substring(match.end))));
    } else {
      paragraph.add(line);
    }
  }
  flush();
  return blocks;
}

TableBlock? _table(List<String> lines) {
  List<String> cells(String line) {
    var text = line;
    if (text.startsWith('|')) text = text.substring(1);
    if (text.endsWith('|')) text = text.substring(0, text.length - 1);
    return [for (final c in text.split('|')) c.trim()];
  }

  List<Runs> runs(String line) => [for (final c in cells(line)) parseRuns(c)];

  final hasHeader = lines.length > 1 && _separator.hasMatch(lines[1]);
  final header = hasHeader && cells(lines.first).any((c) => c.isNotEmpty)
      ? runs(lines.first)
      : <Runs>[];
  final rows = [
    for (final line in lines.skip(hasHeader ? 2 : 0))
      if (!_separator.hasMatch(line) && cells(line).any((c) => c.isNotEmpty))
        runs(line),
  ];
  return header.isEmpty && rows.isEmpty ? null : TableBlock(header, rows);
}

/// Splits on **bold**; drops the markers of italics, code and links.
Runs parseRuns(String source) {
  final text = source
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll('`', '')
      // Single * or _ around words; not inside names like get_balances.
      .replaceAllMapped(
          RegExp(r'(?<![*\w])\*(?![*\s])([^*\n]+?)(?<![*\s])\*(?![*\w])'),
          (m) => m[1]!)
      .replaceAllMapped(
          RegExp(r'(?<![_\w])_(?![_\s])([^_\n]+?)(?<![_\s])_(?![_\w])'),
          (m) => m[1]!);
  final runs = <TextRun>[];
  var end = 0;
  void plain(String s) {
    final cleaned = s.replaceAll('**', '');
    if (cleaned.isNotEmpty) runs.add(TextRun(cleaned));
  }

  for (final m
      in RegExp(r'(\*\*|__)(?=\S)([\s\S]+?)(?<=\S)\1').allMatches(text)) {
    plain(text.substring(end, m.start));
    runs.add(TextRun(m[2]!, bold: true));
    end = m.end;
  }
  plain(text.substring(end));
  return runs;
}

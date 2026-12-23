/// Money math.
///
/// All arithmetic on money happens in integer paise — never raw double
/// arithmetic. Doubles exist only at the storage/display boundary: DB money
/// columns are numeric(12,2), so a stored value converts to paise exactly
/// via [paiseFromDouble]'s round().
library;

final _moneyPattern =
    RegExp(r'^-?(\d{0,10}|\d{1,3}(,\d{2,3})*,\d{3})(\.\d*)?$');

/// Parse user-entered rupee text ("1,234.56") to paise. Returns null for
/// anything unparseable or with more than 2 decimal places.
int? paiseFromText(String text) {
  final trimmed = text.trim();
  // Digits with optional Western or Indian comma grouping; "12,50" is a typo
  // for 12.50, not 1250.
  if (!_moneyPattern.hasMatch(trimmed) || !trimmed.contains(RegExp(r'\d'))) {
    return null;
  }
  final cleaned = trimmed.replaceAll(',', '');
  final negative = cleaned.startsWith('-');
  final body = negative ? cleaned.substring(1) : cleaned;
  if (body.isEmpty) return null;
  final parts = body.split('.');
  if (parts.length > 2) return null;
  final rupees = int.tryParse(parts[0].isEmpty ? '0' : parts[0]);
  if (rupees == null || rupees < 0) return null;
  var paise = 0;
  if (parts.length == 2 && parts[1].isNotEmpty) {
    if (parts[1].length > 2) return null;
    final frac = int.tryParse(parts[1]);
    if (frac == null || frac < 0) return null;
    paise = int.parse(parts[1].padRight(2, '0'));
  }
  final total = rupees * 100 + paise;
  return negative ? -total : total;
}

/// For values already constrained to 2 decimal places (numeric(12,2) columns),
/// round() eliminates the double representation error exactly.
int paiseFromDouble(double value) => (value * 100).round();

double rupeesFromPaise(int paise) => paise / 100;

/// "1234.56" or "1234" — for text fields, notes, and display.
String textFromPaise(int paise) {
  final sign = paise < 0 ? '-' : '';
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final rem = abs % 100;
  return rem == 0
      ? '$sign$rupees'
      : '$sign$rupees.${rem.toString().padLeft(2, '0')}';
}

/// Even split of [totalPaise] across [participants] shares. Rounding rule
///: when the total doesn't divide cleanly, the remainder paise go
/// to the share at [payerIndex] — whoever paid the bill.
List<int> evenSplitPaise(int totalPaise, int participants, int payerIndex) {
  final base = totalPaise ~/ participants;
  final remainder = totalPaise % participants;
  return List.generate(
      participants, (i) => base + (i == payerIndex ? remainder : 0));
}

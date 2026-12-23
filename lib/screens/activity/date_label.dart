import 'package:intl/intl.dart';

import '../../core/format.dart';

/// "December" for a whole month, else "1 to 15 December" or
/// "28 November to 4 December". Either end may be open.
String dateRangeLabel(DateTime? from, DateTime? to) {
  if (from == null && to == null) return 'All dates';
  if (to == null) return 'Since ${dayMonth(from!)}';
  if (from == null) return 'Up to ${dayMonth(to)}';
  final sameMonth = from.year == to.year && from.month == to.month;
  if (sameMonth &&
      from.day == 1 &&
      to.day == DateTime(to.year, to.month + 1, 0).day) {
    return DateFormat(
            from.year == DateTime.now().year ? 'MMMM' : 'MMMM yyyy')
        .format(from);
  }
  if (daysBetween(from, to) == 0) return dayMonth(from);
  return sameMonth
      ? '${from.day} to ${dayMonth(to)}'
      : '${dayMonth(from)} to ${dayMonth(to)}';
}

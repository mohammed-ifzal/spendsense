/// "Checked your balances, bills and budgets", from the tool calls in one
/// turn's messages; null when the answer looked nothing up.
String? checkedLine(Iterable<Map<String, dynamic>> turn) {
  const names = {
    'get_balances': 'balances',
    'get_transactions': 'entries',
    'get_spend_summary': 'spending',
    'get_settlements': 'shared bills',
    'get_recurring': 'bills',
    'get_budgets': 'budgets',
  };
  final used = <String>{
    for (final message in turn)
      if (message['content'] case final List<dynamic> blocks)
        for (final block in blocks)
          if (block is Map && block['type'] == 'tool_use')
            ?names[block['name']],
  }.toList();
  if (used.isEmpty) return null;
  final last = used.removeLast();
  return 'Checked your '
      '${used.isEmpty ? last : '${used.join(', ')} and $last'}';
}

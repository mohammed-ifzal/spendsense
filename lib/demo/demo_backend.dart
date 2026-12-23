// Made-up data and a small stand-in for the database, all in memory. Behind
// "Try the demo" and the screen tests: nothing is sent or saved anywhere.
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Row = Map<String, dynamic>;

/// Who the made-up rows belong to.
var demoUserId = 'demo-user';

final Map<String, List<Row>> db = {
  'accounts': [],
  'transactions': [],
  'people': [],
  'transaction_people': [],
  'category_budgets': [],
  'recurring_payments': [],
  'monthly_summaries': [],
};
var _n = 0;
String nextId() => 'demo-${++_n}';

/// [daysAgo] 0 = today, a few minutes back so it is never in the future.
DateTime ago(int daysAgo, {int minutes = 5}) {
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day - daysAgo);
  final at = DateTime(day.year, day.month, day.day, now.hour,
      now.minute - minutes);
  return at.isBefore(day) ? day : at;
}

String tx(String account, num amount, String? category, String? note, DateTime at,
    {bool credit = false, num? own, int? count}) {
  final id = nextId();
  db['transactions']!.add({
    'id': id, 'user_id': demoUserId, 'account_id': account, 'amount': amount,
    'direction': credit ? 'credit' : 'debit', 'category': category,
    'note': note, 'merchant_raw': null, 'source': 'manual',
    'is_split': own != null, 'own_share': own,
    'split_total': own == null ? null : amount, 'split_count': count,
    'occurred_at': at.toUtc().toIso8601String(),
    'created_at': at.toUtc().toIso8601String(),
  });
  return id;
}

void link(String person, num amount, String? txId, DateTime at,
    {String direction = 'owes_me', String kind = 'share', DateTime? settled, String? note}) {
  db['transaction_people']!.add({
    'id': nextId(), 'user_id': demoUserId, 'transaction_id': txId,
    'person_id': person, 'amount': amount, 'direction': direction,
    'kind': kind, 'settled': settled != null,
    'settled_at': settled?.toUtc().toIso8601String(), 'note': note,
    'created_at': at.toUtc().toIso8601String(),
  });
}

/// A student's last six months. Everything is dated from today, so the demo
/// looks the same whenever it is opened. [entries] false leaves the ledger
/// empty; [balances] false starts the accounts at zero as well.
void seedDemo({bool entries = true, bool balances = true}) {
  for (final t in db.values) {
    t.clear();
  }
  for (final (id, name, limit) in [
    ('spending', 'Spending', 12000),
    ('savings', 'Savings', null),
    ('other', 'Other', null),
  ]) {
    db['accounts']!.add({
      'id': id, 'user_id': demoUserId, 'name': id, 'display_name': name,
      'icon': null, 'starting_balance': 0,
      'monthly_limit': entries ? limit : null,
      'created_at': '2026-01-01T00:00:00Z',
    });
  }
  if (entries) _entries();
  // Land on these balances whatever the entries add up to.
  for (final (id, target) in [
    ('spending', 8452.50),
    ('savings', 24600.0),
    ('other', 1850.0),
  ]) {
    final a = db['accounts']!.firstWhere((a) => a['id'] == id);
    a['starting_balance'] = balances ? target - moved(id) : 0;
  }
}

void _entries() {
  for (final p in ['Meera', 'Rahul', 'Aisha', 'Kabir', 'Priya', 'Dev']) {
    db['people']!.add({'id': p, 'user_id': demoUserId, 'name': p});
  }
  final random = Random(7); // The same "random" amounts every time.
  int around(int low, int high) => low + random.nextInt((high - low) ~/ 5 + 1) * 5;
  T pick<T>(List<T> of) => of[random.nextInt(of.length)];

  for (var d = 184; d >= 1; d--) {
    final day = ago(d);
    final noon = DateTime(day.year, day.month, day.day, 13);
    final evening = DateTime(day.year, day.month, day.day, 18);
    switch (day.day) {
      case 1:
        tx('spending', 11000, 'income', 'Allowance from home', noon, credit: true);
      case 2:
        tx('spending', 1500, 'transfer', 'Moved to Savings', noon);
        tx('savings', 1500, 'transfer', 'Moved from Spending', noon, credit: true);
      case 3:
        tx('spending', 3200, 'bills', 'Hostel mess fee', noon);
      case 5:
        tx('spending', 119, 'subscriptions', 'Music plan', noon);
      case 10:
        tx('savings', 3500, 'income', 'Maths tutoring', noon, credit: true);
      case 14:
        tx('other', 240, 'other', 'Club fund snacks', noon);
    }
    switch (day.weekday) {
      case DateTime.saturday:
        tx('spending', around(280, 520), 'food', pick(['Groceries', 'Pizza night', 'Biryani']), evening);
        if (d % 4 == 0) tx('spending', around(180, 320), 'entertainment', 'Movie ticket', evening);
      case DateTime.sunday:
        break; // Mostly no-spend days.
      default:
        if (random.nextInt(5) > 0) {
          tx('spending', around(40, 95), 'food', pick(['Canteen lunch', 'Chai and samosa', 'Dosa']), noon);
        }
        if (day.weekday.isEven) {
          tx('spending', around(60, 130), 'transport', pick(['Auto to college', 'Bus pass top-up', 'Cab home']), evening);
        }
    }
    if (d % 19 == 4) {
      tx('spending', around(350, 990), 'shopping', pick(['T-shirt', 'Phone cover', 'Backpack', 'Shoes']), evening);
    }
    if (d % 23 == 6) {
      tx('spending', around(90, 380), 'education', pick(['Printouts', 'Lab record', 'Second-hand textbook']), evening);
    }
    if (d % 28 == 24) {
      tx('spending', 349, 'bills', 'Phone recharge', noon);
    }
    if (d == 47) tx('spending', 220, 'health', 'Pharmacy', evening);
  }

  final dinner = tx('spending', 500, 'food', 'Team dinner', ago(0), own: 100, count: 5);
  for (final p in ['Meera', 'Rahul', 'Aisha', 'Kabir']) {
    link(p, 100, dinner, ago(0));
  }
  tx('spending', 200, 'transport', 'Metro card recharge', ago(0, minutes: 90));
  final gift = tx('spending', 500, 'shopping', 'Gift for Aisha', ago(8), own: 250, count: 2);
  link('Meera', 250, gift, ago(8));
  final lunch = tx('spending', 360, 'food', 'Lunch', ago(25), own: 180, count: 2);
  final paidBack = tx('spending', 180, 'repayment', 'Repayment from Meera', ago(23), credit: true);
  link('Meera', 180, lunch, ago(25), settled: ago(23));
  link('Meera', 180, paidBack, ago(23), kind: 'repayment', settled: ago(23));
  link('Priya', 240, null, ago(12), direction: 'i_owe', note: 'Cab to the airport');
  link('Dev', 150, null, ago(14), direction: 'i_owe', settled: ago(9), note: 'Movie');

  for (final (c, a) in [
    ('food', 3000),
    ('transport', 1200),
    ('shopping', 700),
    ('subscriptions', 300),
  ]) {
    db['category_budgets']!.add(
        {'id': nextId(), 'user_id': demoUserId, 'category': c, 'monthly_amount': a});
  }
  final now = DateTime.now();
  DateTime next(int day) => now.day < day
      ? DateTime(now.year, now.month, day)
      : DateTime(now.year, now.month + 1, day);
  for (final (name, amount, category, due) in [
    ('Phone recharge', 349, 'bills', DateTime(now.year, now.month, now.day + 4)),
    ('Hostel mess fee', 3200, 'bills', next(3)),
    ('Music plan', 119, 'subscriptions', next(5)),
  ]) {
    db['recurring_payments']!.add({
      'id': nextId(), 'user_id': demoUserId, 'name': name, 'amount': amount,
      'account_id': 'spending', 'category': category, 'cadence': 'monthly',
      'next_due': due.toIso8601String().split('T').first, 'anchor_day': due.day,
      'last_paid_transaction_id': null, 'active': true,
    });
  }
}

double moved(String account) => db['transactions']!
    .where((t) => t['account_id'] == account)
    .fold(0.0, (s, t) => s + (t['amount'] as num) * (t['direction'] == 'credit' ? 1 : -1));

bool _match(Row row, String column, String filter) {
  final dot = filter.indexOf('.');
  final op = filter.substring(0, dot);
  final arg = filter.substring(dot + 1);
  final v = row[column];
  int compare() {
    if (v is num) return v.compareTo(num.parse(arg));
    final a = DateTime.tryParse('$v'), b = DateTime.tryParse(arg);
    return a != null && b != null ? a.compareTo(b) : '$v'.compareTo(arg);
  }
  return switch (op) {
    'eq' => '$v' == arg,
    'neq' => '$v' != arg,
    'gt' => v != null && compare() > 0,
    'gte' => v != null && compare() >= 0,
    'lt' => v != null && compare() < 0,
    'lte' => v != null && compare() <= 0,
    'is' => arg == 'null' ? v == null : '$v' == arg,
    'not' => !_match(row, column, arg),
    'in' => arg.substring(1, arg.length - 1).split(',').map((s) => s.replaceAll('"', '')).contains('$v'),
    'ilike' => v != null &&
        '$v'.toLowerCase().contains(arg.replaceAll(RegExp('["%]'), '').toLowerCase()),
    _ => true,
  };
}

Row _expand(String table, Row r, String select) => {
      ...r,
      if (select.contains('people('))
        'people': db['people']!.where((p) => p['id'] == r['person_id']).firstOrNull,
      if (select.contains('transactions('))
        'transactions': db['transactions']!.where((t) => t['id'] == r['transaction_id']).firstOrNull,
    };

/// Answers one database request the way PostgREST would.
http.Response answer(http.Request req) {
  final path = req.url.path;
  final table = path.split('/').last;
  if (path.contains('/rpc/')) return rpc(table, jsonDecode(req.body) as Row);
  final rows = table == 'account_balances'
      ? [
          for (final a in db['accounts']!)
            {'account_id': a['id'], 'user_id': demoUserId, 'balance': (a['starting_balance'] as num) + moved(a['id'] as String)}
        ]
      : db[table]!;
  final params = req.url.queryParameters;
  bool matches(Row r) {
    // All values: a date range is two filters on one column.
    for (final e in [
      for (final all in req.url.queryParametersAll.entries)
        for (final v in all.value) MapEntry(all.key, v),
    ]) {
      if (const {'select', 'order', 'limit', 'offset', 'on_conflict', 'columns'}.contains(e.key)) continue;
      if (e.key == 'or') {
        final parts = e.value.substring(1, e.value.length - 1).split(',');
        if (!parts.any((p) => _match(r, p.split('.').first, p.substring(p.indexOf('.') + 1)))) return false;
      } else if (!_match(r, e.key, e.value)) {
        return false;
      }
    }
    return true;
  }

  switch (req.method) {
    case 'GET':
      var out = rows.where(matches).map((r) => _expand(table, r, params['select'] ?? '')).toList();
      for (final o in (params['order'] ?? '').split(',').reversed.where((o) => o.isNotEmpty)) {
        final [column, dir, ...] = o.split('.');
        out.sort((a, b) => '${a[column]}'.compareTo('${b[column]}') * (dir == 'desc' ? -1 : 1));
      }
      final offset = int.parse(params['offset'] ?? '0');
      out = out.skip(offset).take(int.parse(params['limit'] ?? '1000')).toList();
      return single(req, out);
    case 'POST':
      final body = jsonDecode(req.body);
      final keys = (params['on_conflict'] ?? 'id').split(',');
      final saved = <Row>[];
      for (final r in (body is List ? body : [body]).cast<Row>()) {
        final old = rows.where((x) => keys.every((k) => r[k] != null && x[k] == r[k])).firstOrNull;
        if (old != null) {
          if (!(req.headers['Prefer'] ?? req.headers['prefer'] ?? '').contains('ignore')) old.addAll(r);
          saved.add(old);
        } else {
          final row = {
            'id': nextId(), 'created_at': DateTime.now().toUtc().toIso8601String(),
            if (table == 'transaction_people') 'settled': false,
            if (table == 'recurring_payments') 'active': true, ...r,
          };
          rows.add(row);
          saved.add(row);
        }
      }
      return single(req, saved, 201);
    case 'PATCH':
      final hit = rows.where(matches).toList();
      for (final r in hit) {
        r.addAll(jsonDecode(req.body) as Row);
      }
      return single(req, hit);
    case 'DELETE':
      final ids = rows.where(matches).map((r) => r['id']).toSet();
      rows.removeWhere((r) => ids.contains(r['id']));
      if (table == 'transactions') {
        db['transaction_people']!.removeWhere((l) => ids.contains(l['transaction_id']));
      }
      return json([]);
  }
  return json([]);
}

http.Response rpc(String name, Row args) {
  if (name == 'save_transaction') {
    final t = args['p_tx'] as Row;
    db['transactions']!.removeWhere((x) => x['id'] == t['id']);
    db['transactions']!.add({...t, 'created_at': t['occurred_at']});
    final links = args['p_links'] as List?;
    if (links != null) {
      db['transaction_people']!.removeWhere((l) => l['transaction_id'] == t['id']);
      for (final l in links.cast<Row>()) {
        link(person(l['name'] as String), l['amount'] as num, t['id'] as String, DateTime.now());
      }
    }
  } else if (name == 'record_repayment') {
    final p = args['p_person_id'] as String;
    final open = db['transaction_people']!.where((l) => l['person_id'] == p && l['settled'] == false).toList();
    final net = open.fold(0.0, (s, l) => s + (l['amount'] as num) * (l['direction'] == 'owes_me' ? 1 : -1) * (l['kind'] == 'repayment' ? -1 : 1));
    final amount = args['p_amount'] as num;
    if (amount <= 0 || amount > net.abs()) {
      return json({'code': 'P0001', 'message': 'Repayment must be between 0 and the ${net.abs()} outstanding.'}, 400);
    }
    final id = tx(args['p_account_id'] as String, amount, 'repayment', 'Repayment ${net > 0 ? 'from' : 'to'} $p', DateTime.now(), credit: net > 0);
    link(p, amount, id, DateTime.now(), direction: net > 0 ? 'owes_me' : 'i_owe', kind: 'repayment');
    if (amount == net.abs()) {
      for (final l in db['transaction_people']!.where((l) => l['person_id'] == p)) {
        if (l['settled'] == false) {
          l['settled'] = true;
          l['settled_at'] = DateTime.now().toUtc().toIso8601String();
        }
      }
    }
  }
  return http.Response('', 204);
}

String person(String name) {
  final old = db['people']!.where((p) => (p['name'] as String).toLowerCase() == name.toLowerCase()).firstOrNull;
  if (old != null) return old['id'] as String;
  db['people']!.add({'id': name, 'user_id': demoUserId, 'name': name});
  return name;
}

http.Response json(Object? body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

http.Response single(http.Request req, List<Row> rows, [int status = 200]) =>
    (req.headers['Accept'] ?? req.headers['accept'] ?? '').contains('vnd.pgrst.object')
        ? rows.isEmpty
            ? json({'code': 'PGRST116', 'message': 'no rows', 'details': '0 rows'}, 406)
            : json(rows.first, status)
        : json(rows, status);


/// The database and nothing else: any other request is refused, so the demo
/// can't reach the network.
final demoClient = MockClient((r) async {
  await Future<void>.delayed(const Duration(milliseconds: 60));
  final res = r.url.path.contains('/rest/v1/')
      ? answer(r)
      : r.url.path.endsWith('/logout')
          ? http.Response('', 204)
          : json({'message': 'Not in the demo'}, 404);
  return http.Response.bytes(res.bodyBytes, res.statusCode,
      headers: res.headers, request: r);
});

Row demoSession() {
  String b64(Row m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return {
    'access_token':
        '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64({'sub': demoUserId, 'exp': 4102444800})}.sig',
    'refresh_token': 'r', 'token_type': 'bearer', 'expires_in': 3600,
    'user': {
      'id': demoUserId, 'aud': 'authenticated', 'email': 'you@example.com',
      'app_metadata': <String, Object>{}, 'user_metadata': <String, Object>{},
      'created_at': '2026-01-01T00:00:00Z',
    },
  };
}

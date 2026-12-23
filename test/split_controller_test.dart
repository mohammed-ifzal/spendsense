import 'package:finance_tracker/models/person.dart';
import 'package:finance_tracker/screens/transactions/split_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

SplitController split(String amount, List<String> names) {
  final c = SplitController(TextEditingController(text: amount));
  names.forEach(c.addPerson);
  return c;
}

List<int?> shares(SplitController c) =>
    [c.mySharePaise, ...c.people.map((p) => p.paise)];

TransactionPersonLink saved(String name, int paise) => TransactionPersonLink(
    id: name, transactionId: 't', personId: name, personName: name,
    amountPaise: paise, direction: SettleDirection.owesMe,
    kind: SettleKind.share, settled: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('people start on an even split, odd paise are mine', () {
    final c = split('100', ['A', 'B']);
    expect(shares(c), [3334, 3333, 3333]);
    expect(c.reconciled, isTrue);
  });

  test('a typed share stays; the rest re-split live', () {
    final c = split('500', ['Meera', 'Rahul', 'Aisha', 'Kabir']);
    c.people[0].controller.text = '140';
    c.edited(c.people[0]);
    expect(shares(c), [9000, 14000, 9000, 9000, 9000]);
    c.amount.text = '600';
    c.allocate();
    expect(shares(c), [11500, 14000, 11500, 11500, 11500]);
    c.release(c.people[0]);
    expect(shares(c), [12000, 12000, 12000, 12000, 12000]);
  });

  test('my share typed: odd paise go to the first untouched person', () {
    final c = split('100', ['A', 'B', 'C']);
    c.myShare.text = '0';
    c.edited(null);
    expect(shares(c), [0, 3334, 3333, 3333]);
  });

  test('one paisa off blocks saving, either way', () {
    final c = split('100', ['A']);
    c.myShare.text = '50';
    c.edited(null);
    c.people[0].controller.text = '49.99';
    c.edited(c.people[0]);
    expect(c.gapPaise, 1);
    expect(c.reconciled, isFalse);
    c.people[0].controller.text = '50.01';
    c.edited(c.people[0]);
    expect(c.gapPaise, -1);
    expect(c.reconciled, isFalse);
    c.people[0].controller.text = '50.00';
    c.edited(c.people[0]);
    expect(c.reconciled, isTrue);
  });

  test('too much typed: the others drop to zero and it stays blocked', () {
    final c = split('100', ['A', 'B']);
    c.people[0].controller.text = '120';
    c.edited(c.people[0]);
    expect(shares(c), [0, 12000, 0]);
    expect(c.gapPaise, -2000);
  });

  test('half-typed or negative shares never reconcile', () {
    final c = split('100', ['A']);
    c.people[0].controller.text = '';
    c.edited(c.people[0]);
    expect(c.reconciled, isFalse);
    c.people[0].controller.text = '-10';
    c.myShare.text = '110';
    expect(c.reconciled, isFalse);
  });

  test('a loaded split is left alone until changed', () {
    final c = SplitController(TextEditingController(text: '500'));
    c.load(ownSharePaise: 10000, links: [saved('A', 15000), saved('B', 25000)]);
    expect(c.reconciled, isTrue);
    expect(c.changes, isNull);
    c.amount.text = '600';
    c.allocate();
    expect(c.gapPaise, 10000, reason: 'saved shares never move by themselves');
    c.splitEvenly();
    expect(c.changes!.map((p) => p.amountPaise), [20000, 20000]);
    c.clear();
    expect(c.changes, isEmpty, reason: 'an empty list removes the shares');
  });

  test('old rows without own_share derive it', () {
    final c = SplitController(TextEditingController(text: '500'));
    c.load(links: [saved('A', 40000)]);
    expect(c.mySharePaise, 10000);
  });

  test('removing someone gives their share back; names are not repeated', () {
    final c = split('90', ['A', 'B', 'a ']);
    expect(c.people.length, 2);
    c.removePerson('B');
    expect(shares(c), [4500, 4500]);
  });
}

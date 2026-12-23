import 'package:flutter/widgets.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../models/person.dart';

/// One person's share of a bill I paid. They always owe me; payables are
/// standalone and live on the People tab.
class SplitShare {
  final String name;
  final TextEditingController controller;

  /// Typed by the user (or loaded): it never moves on its own. Only
  /// untouched shares absorb what is left.
  bool touched;

  SplitShare(this.name, this.controller, {this.touched = false});

  int? get paise => paiseFromText(controller.text);
}

/// Split maths of the entry form. [amount] is the
/// full bill I paid; my own share plus everyone's must equal it exactly, and
/// saving is blocked until it does. Integer paise throughout.
class SplitController extends ChangeNotifier {
  final TextEditingController amount;
  final myShare = TextEditingController();
  bool myShareTouched = false;
  final List<SplitShare> people = [];

  /// The people as loaded, so an untouched section isn't rewritten on save
  /// (that would reset who has settled).
  String _saved = '';

  SplitController(this.amount) {
    amount.addListener(notifyListeners);
    myShare.addListener(notifyListeners);
  }

  @override
  void dispose() {
    amount.removeListener(notifyListeners);
    myShare.dispose();
    for (final p in people) {
      p.controller.dispose();
    }
    super.dispose();
  }

  bool get hasPeople => people.isNotEmpty;

  /// The amount: the full bill.
  int? get amountPaise => paiseFromText(amount.text);
  int? get mySharePaise => paiseFromText(myShare.text);

  /// Everyone else's shares, or null while any field is invalid.
  int? get receivablesPaise {
    var sum = 0;
    for (final p in people) {
      final share = p.paise;
      if (share == null || share < 0) return null;
      sum += share;
    }
    return sum;
  }

  int? get allocatedPaise {
    final my = mySharePaise;
    final others = receivablesPaise;
    if (my == null || my < 0 || others == null) return null;
    return my + others;
  }

  /// Positive: still to share. Negative: too much. Null while something is
  /// invalid.
  int? get gapPaise {
    final total = amountPaise;
    final allocated = allocatedPaise;
    if (total == null || total <= 0 || allocated == null) return null;
    return total - allocated;
  }

  /// The hard rule. True without people: there is nothing to add up.
  bool get reconciled => !hasPeople || gapPaise == 0;

  String get _signature =>
      people.map((p) => '${p.name}|${p.paise ?? -1}').join(';');

  /// What to send with the save: null leaves the stored shares alone.
  List<SplitPersonInput>? get changes => _signature == _saved
      ? null
      : [
          for (final p in people)
            SplitPersonInput(
              name: p.name,
              amountPaise: p.paise!,
              direction: SettleDirection.owesMe,
            ),
        ];

  bool get hadPeople => _saved.isNotEmpty;

  /// Loaded values count as touched: changing one share of a saved split must
  /// not rewrite the others.
  void load({int? ownSharePaise, List<TransactionPersonLink> links = const []}) {
    if (ownSharePaise != null) {
      myShare.text = moneyInput(ownSharePaise);
      myShareTouched = true;
    }
    for (final l in links) {
      _add(l.personName, touched: true, paise: l.amountPaise);
    }
    // Old rows without own_share: it is the amount less the shares.
    if (hasPeople && myShare.text.isEmpty) {
      final total = amountPaise;
      final others = receivablesPaise;
      if (total != null && others != null && total >= others) {
        myShare.text = moneyInput(total - others);
        myShareTouched = true;
      }
    }
    _saved = _signature;
    notifyListeners();
  }

  void _add(String name, {bool touched = false, int? paise}) =>
      people.add(SplitShare(
        name,
        TextEditingController(text: paise == null ? '' : moneyInput(paise))
          ..addListener(notifyListeners),
        touched: touched,
      ));

  int _indexOf(String name) => people
      .indexWhere((p) => p.name.toLowerCase() == name.trim().toLowerCase());

  bool contains(String name) => _indexOf(name) != -1;

  /// New people join the shares that adjust by themselves. A name already
  /// listed is left as it is.
  void addPerson(String name) {
    if (name.trim().isEmpty || contains(name)) return;
    _add(name.trim());
    allocate();
    notifyListeners();
  }

  /// Their share flows back to the ones that adjust by themselves.
  void removePerson(String name) {
    final i = _indexOf(name);
    if (i == -1) return;
    _disposeLater(people.removeAt(i));
    allocate();
    notifyListeners();
  }

  /// Not a split any more.
  void clear() {
    people
      ..forEach(_disposeLater)
      ..clear();
    myShare.clear();
    myShareTouched = false;
    notifyListeners();
  }

  /// The field may still be on screen this frame.
  void _disposeLater(SplitShare share) => WidgetsBinding.instance
      .addPostFrameCallback((_) => share.controller.dispose());

  /// Call when the user types in a share; null is my own.
  void edited(SplitShare? share) {
    share == null ? myShareTouched = true : share.touched = true;
    allocate();
    notifyListeners();
  }

  /// Back to adjusting by itself.
  void release(SplitShare? share) {
    share == null ? myShareTouched = false : share.touched = false;
    allocate();
    notifyListeners();
  }

  /// Even split, every share adjusting by itself again. I paid, so the odd
  /// paise are mine.
  void splitEvenly() {
    final total = amountPaise;
    if (total == null || total <= 0) return;
    final shares = evenSplitPaise(total, people.length + 1, 0);
    myShareTouched = false;
    myShare.text = moneyInput(shares[0]);
    for (final (i, p) in people.indexed) {
      p.touched = false;
      p.controller.text = moneyInput(shares[i + 1]);
    }
    notifyListeners();
  }

  /// Whatever the touched shares leave is split evenly over the untouched
  /// ones. Odd paise go to mine if it is untouched, else to the first
  /// untouched person. When the touched ones already exceed the bill, the
  /// rest become zero and [gapPaise] shows by how much.
  void allocate() {
    if (!hasPeople) return;
    final total = amountPaise;
    if (total == null || total <= 0) return;

    var fixed = 0;
    if (myShareTouched) {
      final v = mySharePaise;
      if (v == null) return; // half-typed: wait for a valid number
      fixed += v;
    }
    for (final p in people.where((p) => p.touched)) {
      final v = p.paise;
      if (v == null) return;
      fixed += v;
    }
    final open = [
      if (!myShareTouched) myShare,
      for (final p in people)
        if (!p.touched) p.controller,
    ];
    if (open.isEmpty) return;
    final left = total - fixed;
    final shares = left <= 0
        ? List.filled(open.length, 0)
        : evenSplitPaise(left, open.length, 0);
    for (final (i, c) in open.indexed) {
      c.text = moneyInput(shares[i]);
    }
  }
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/services/who_owes_me_import.dart';
import 'package:iou_tracker/models/ledger.dart';

const _inr = 'inr-id';
const _usd = 'usd-id';

String _backup(Map<String, List<Map<String, Object?>>> people) => jsonEncode({
      'version': 2,
      'map_currencies': {
        _inr: {'id': _inr, 'shortName': '₹', 'name': 'Indian Rupee'},
        _usd: {'id': _usd, 'shortName': r'$', 'name': 'US Dollar'},
      },
      'map_people': {
        for (final (i, entry) in people.entries.indexed)
          'p$i': {'id': 'p$i', 'name': entry.key, 'events': entry.value},
      },
      'history': [],
    });

Map<String, Object?> _e(int cents, int time,
        [String? name, String cur = _inr]) =>
    {
      'cents': cents,
      'time': time,
      'currencyId': cur,
      if (name != null) 'name': name
    };

void main() {
  test('positive entries become lent debts, other negatives borrowed', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Asha': [_e(50000, 1, 'Dinner'), _e(-12000, 2, 'Recharge')],
    }));
    final events = plan.people.single.events;
    expect(events.map((d) => (d.kind, d.amountPaise, d.note)), [
      (EntryKind.lent, 50000, 'Dinner'),
      (EntryKind.borrowed, 12000, 'Recharge')
    ]);
    expect(plan.people.single.netPaise, 38000);
  });

  test('one settlement across several loans stays one repayment', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Bo': [_e(30000, 1, 'A'), _e(20000, 2, 'B'), _e(-40000, 3, 'Settlement')],
    }));
    final entries = plan.people.single.events;
    expect(entries.length, 3);
    expect(entries.last.kind, EntryKind.received);
    expect(entries.last.amountPaise, 40000);
    expect(plan.people.single.netPaise, 10000);
    final book = Ledger();
    expect(plan.apply(book, 'owner'), 3);
    expect(plan.apply(book, 'owner'), 0);
    expect(book.balances.values.single, 10000);
  });

  test('overpayment remains a single repayment and reverses the balance', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Cy': [_e(10000, 1), _e(-15000, 2, 'settlement')],
    }));
    final entries = plan.people.single.events;
    expect(entries.last.kind, EntryKind.received);
    expect(entries.last.amountPaise, 15000);
    expect(plan.people.single.netPaise, -5000);
  });

  test('entries are applied in time order, not file order', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Di': [_e(-10000, 5, 'Settlement'), _e(10000, 1, 'Lunch')],
    }));
    expect(plan.people.single.events.first.kind, EntryKind.lent);
    expect(plan.people.single.netPaise, 0);
  });

  test('a v1 FIFO settlement split across rows is recognized on reimport', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Bo': [_e(5000, 1), _e(-8000, 2, 'Settlement')]
    }));
    final book = Ledger();
    plan.apply(book, 'owner');
    final personId = book.people.keys.single;
    book.imported.clear();
    book.entries.clear();
    for (final (id, time, amount, kind) in [
      ('loan', 1, 5000, EntryKind.lent),
      ('payment:old', 2, 5000, EntryKind.received),
      ('remainder', 2, 3000, EntryKind.borrowed)
    ]) {
      book.entries[id] = LedgerEntry(
          id: id,
          personId: personId,
          kind: kind,
          amountPaise: amount,
          date: DateTime.fromMillisecondsSinceEpoch(time),
          note: time == 2 ? 'Settlement' : null);
    }
    expect(plan.apply(book, 'owner'), 0);
    expect(book.balances.values.single, -3000);
  });

  test('non-rupee entries are skipped and reported', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Ed': [_e(10000, 1, 'Taxi'), _e(500, 2, 'Gum', _usd)],
    }));
    expect(plan.entryCount, 1);
    expect(plan.skippedCurrencies, {'US Dollar': 1});
  });

  test('people with no entries are kept', () {
    final plan = WhoOwesMeImporter.parse(_backup({'Fay': []}));
    expect(plan.people.single.name, 'Fay');
    expect(plan.entryCount, 0);
  });

  test(
      'identical distinct source events survive and deleted imports stay deleted on retry',
      () {
    final event = _e(-2500, 1, 'Settlement');
    final book = Ledger();
    final two = WhoOwesMeImporter.parse(_backup({
      'Cy': [event, event]
    }));
    expect(two.apply(book, 'owner'), 2);
    book.entries.remove(book.entries.keys.first);
    expect(two.apply(book, 'owner'), 0);
    final three = WhoOwesMeImporter.parse(_backup({
      'Cy': [event, event, event]
    }));
    expect(three.apply(book, 'owner'), 1);
    expect(book.balances.values.single, -5000);
  });

  test('rejects files that are not a backup', () {
    expect(() => WhoOwesMeImporter.parse('hello'),
        throwsA(isA<ImportFormatException>()));
    expect(() => WhoOwesMeImporter.parse('{"foo": 1}'),
        throwsA(isA<ImportFormatException>()));
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/services/who_owes_me_import.dart';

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
    final debts = plan.people.single.debts;
    expect(debts.map((d) => (d.lent, d.amountPaise, d.description)),
        [(true, 50000, 'Dinner'), (false, 12000, 'Recharge')]);
    expect(plan.people.single.netPaise, 38000);
  });

  test('settlements pay off the oldest lent debts first', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Bo': [_e(30000, 1, 'A'), _e(20000, 2, 'B'), _e(-40000, 3, 'Settlement')],
    }));
    final debts = plan.people.single.debts;
    expect(debts.length, 2);
    expect(debts[0].status, 'paid');
    expect(debts[1].paidPaise, 10000);
    expect(debts[1].status, 'partially_paid');
    expect(plan.people.single.netPaise, 10000);
    expect(plan.paymentCount, 2);
  });

  test('settlement larger than what is owed leaves a borrowed remainder', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Cy': [_e(10000, 1), _e(-15000, 2, 'settlement')],
    }));
    final debts = plan.people.single.debts;
    expect(debts.last.lent, isFalse);
    expect(debts.last.amountPaise, 5000);
    expect(plan.people.single.netPaise, -5000);
  });

  test('entries are applied in time order, not file order', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Di': [_e(-10000, 5, 'Settlement'), _e(10000, 1, 'Lunch')],
    }));
    expect(plan.people.single.debts.single.status, 'paid');
    expect(plan.people.single.netPaise, 0);
  });

  test('non-rupee entries are skipped and reported', () {
    final plan = WhoOwesMeImporter.parse(_backup({
      'Ed': [_e(10000, 1, 'Taxi'), _e(500, 2, 'Gum', _usd)],
    }));
    expect(plan.debtCount, 1);
    expect(plan.skippedCurrencies, {'US Dollar': 1});
  });

  test('people with no entries are kept', () {
    final plan = WhoOwesMeImporter.parse(_backup({'Fay': []}));
    expect(plan.people.single.name, 'Fay');
    expect(plan.debtCount, 0);
  });

  test('rejects files that are not a backup', () {
    expect(() => WhoOwesMeImporter.parse('hello'),
        throwsA(isA<ImportFormatException>()));
    expect(() => WhoOwesMeImporter.parse('{"foo": 1}'),
        throwsA(isA<ImportFormatException>()));
  });
}

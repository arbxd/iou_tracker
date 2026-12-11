import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/ledger_file.dart';

const _inr = LedgerFile.rupeeId;
const _usd = 'usd-id';

String _whoOwesMe(Map<String, List<Map<String, Object?>>> people) =>
    jsonEncode({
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

Person _person(String id, String name, {String owner = 'device'}) => Person(
    id: id,
    userId: owner,
    name: name,
    phone: '98765',
    avatarColorIndex: 3,
    createdAt: DateTime(2026, 1, 2));

LedgerEntry _entry(String id, EntryKind kind, int paise, int day,
        {String? note, DateTime? due, String? split}) =>
    LedgerEntry(
        id: id,
        personId: 'asha',
        kind: kind,
        amountPaise: paise,
        date: DateTime(2026, 3, day, 10, 30),
        note: note,
        dueDate: due,
        splitGroupId: split);

void main() {
  test('an export restores every detail and re-importing adds nothing', () {
    final book = Ledger(people: {
      'asha': _person('asha', 'Asha')
    }, entries: {
      for (final e in [
        _entry('a', EntryKind.lent, 50000, 1,
            note: 'Dinner', due: DateTime(2026, 4, 1), split: 'trip'),
        _entry('b', EntryKind.borrowed, 12050, 2),
        _entry('c', EntryKind.received, 20000, 3),
        _entry('d', EntryKind.repaid, 1000, 4, note: 'Change'),
      ])
        e.id: e
    });
    final plan = LedgerFile.parse(LedgerFile.export(book));
    final restored = Ledger();
    expect(plan.apply(restored, 'device'), 4);
    expect(restored.balances, book.balances);
    expect(restored.people['asha']!.phone, '98765');
    expect(restored.people['asha']!.avatarColorIndex, 3);
    expect(restored.people['asha']!.createdAt, DateTime(2026, 1, 2));
    for (final e in book.entries.values) {
      final r = restored.entries[e.id]!;
      expect((r.kind, r.amountPaise, r.date, r.note, r.dueDate, r.splitGroupId),
          (e.kind, e.amountPaise, e.date, e.note, e.dueDate, e.splitGroupId));
    }
    expect(plan.apply(restored, 'device'), 0);
  });

  test('an export has the Who Owes Me backup structure', () {
    final book = Ledger(
        people: {'asha': _person('asha', 'Asha')},
        entries: {'a': _entry('a', EntryKind.received, 5000, 1)});
    final json = jsonDecode(LedgerFile.export(book)) as Map<String, dynamic>;
    expect(json.keys.toSet(), {
      'currency_ids',
      'history',
      'infoTags',
      'map_currencies',
      'map_people',
      'people_ids',
      'version'
    });
    expect(json['version'], 2);
    expect(json['people_ids'], ['asha']);
    expect(json['map_currencies'][_inr]['shortName'], '₹');
    final event = json['map_people']['asha']['events'].single as Map;
    expect(event, containsPair('cents', -5000));
    expect(event, containsPair('currencyId', _inr));
    expect(event, containsPair('isFromWidget', false));
    expect(event['name'], 'Settlement');
    expect(event['time'], DateTime(2026, 3, 1, 10, 30).millisecondsSinceEpoch);
  });

  test('Who Owes Me backups: signs, settlements and other currencies', () {
    final plan = LedgerFile.parse(_whoOwesMe({
      'Asha': [
        _e(50000, 1, 'Dinner'),
        _e(-12000, 2, 'Recharge'),
        _e(-30000, 3, 'Settlement'),
        _e(900, 4, 'Coffee', _usd),
      ],
    }));
    final events = plan.people.single.events;
    expect(events.map((d) => (d.kind, d.amountPaise, d.note)), [
      (EntryKind.lent, 50000, 'Dinner'),
      (EntryKind.borrowed, 12000, 'Recharge'),
      (EntryKind.received, 30000, 'Settlement'),
    ]);
    expect(plan.skippedCurrencies, {'US Dollar': 1});
    expect(plan.people.single.netPaise, 8000);
  });

  test('a file without event IDs can be imported twice without duplicates', () {
    final raw = _whoOwesMe({
      'Bo': [_e(1000, 1), _e(1000, 1), _e(-500, 2, 'settle')]
    });
    final book = Ledger();
    expect(LedgerFile.parse(raw).apply(book, 'device'), 3);
    expect(LedgerFile.parse(raw).apply(book, 'device'), 0);
    expect(book.balances.values.single, 1500);
  });

  test('people are matched by name, and existing records are kept', () {
    final book = Ledger(
        people: {'asha': _person('asha', 'Asha')},
        entries: {'a': _entry('a', EntryKind.lent, 1000, 1)});
    final added = LedgerFile.parse(_whoOwesMe({
      'asha ': [_e(2000, 5)],
      'Cy': [_e(-300, 6)],
    })).apply(book, 'device');
    expect(added, 2);
    expect(book.people.length, 2);
    expect(book.balances['asha'], 3000);
    book.validate('device');
  });

  test('files that are not backups are rejected with a clear message', () {
    expect(() => LedgerFile.parse('not json'),
        throwsA(isA<ImportFormatException>()));
    expect(() => LedgerFile.parse('{"people": []}'),
        throwsA(isA<ImportFormatException>()));
  });
}

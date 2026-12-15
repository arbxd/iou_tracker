import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/ledger_file.dart';
import 'package:iou_tracker/services/backup_crypto.dart';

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

Map<String, Object?> _e(
  int cents,
  int time, [
  String? name,
  String cur = _inr,
]) => {
  'cents': cents,
  'time': time,
  'currencyId': cur,
  if (name != null) 'name': name,
};

Person _person(String id, String name, {String owner = 'device'}) => Person(
  id: id,
  userId: owner,
  name: name,
  phone: '98765',
  avatarColorIndex: 3,
  createdAt: DateTime(2026, 1, 2),
);

LedgerEntry _entry(
  String id,
  EntryKind kind,
  int paise,
  int day, {
  String? note,
  DateTime? due,
  String? split,
}) => LedgerEntry(
  id: id,
  personId: 'asha',
  kind: kind,
  amountPaise: paise,
  date: DateTime(2026, 3, day, 10, 30),
  note: note,
  dueDate: due,
  splitGroupId: split,
);

void main() {
  test('an export restores every detail and re-importing adds nothing', () {
    final book = Ledger(
      people: {'asha': _person('asha', 'Asha')},
      entries: {
        for (final e in [
          _entry(
            'a',
            EntryKind.lent,
            50000,
            1,
            note: 'Dinner',
            due: DateTime(2026, 4, 1),
            split: 'trip',
          ),
          _entry('b', EntryKind.borrowed, 12050, 2),
          _entry('c', EntryKind.received, 20000, 3),
          _entry('d', EntryKind.repaid, 1000, 4, note: 'Change'),
        ])
          e.id: e,
      },
    );
    final plan = LedgerFile.parse(LedgerFile.export(book));
    final restored = Ledger();
    expect(plan.apply(restored, 'device'), 4);
    expect(restored.balances, book.balances);
    expect(restored.people['asha']!.phone, '98765');
    expect(restored.people['asha']!.avatarColorIndex, 3);
    expect(restored.people['asha']!.createdAt, DateTime(2026, 1, 2));
    for (final e in book.entries.values) {
      final r = restored.entries[e.id]!;
      expect(
        (r.kind, r.amountPaise, r.date, r.note, r.dueDate, r.splitGroupId),
        (e.kind, e.amountPaise, e.date, e.note, e.dueDate, e.splitGroupId),
      );
    }
    expect(plan.apply(restored, 'device'), 0);
  });

  test('an export has the Who Owes Me backup structure', () {
    final book = Ledger(
      people: {'asha': _person('asha', 'Asha')},
      entries: {'a': _entry('a', EntryKind.received, 5000, 1)},
    );
    final json = jsonDecode(LedgerFile.export(book)) as Map<String, dynamic>;
    expect(json.keys.toSet(), {
      'currency_ids',
      'history',
      'infoTags',
      'map_currencies',
      'map_people',
      'people_ids',
      'version',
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
    final plan = LedgerFile.parse(
      _whoOwesMe({
        'Asha': [
          _e(50000, 1, 'Dinner'),
          _e(-12000, 2, 'Recharge'),
          _e(-30000, 3, 'Settlement'),
          _e(900, 4, 'Coffee', _usd),
        ],
      }),
    );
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
      'Bo': [_e(1000, 1), _e(1000, 1), _e(-500, 2, 'settle')],
    });
    final book = Ledger();
    expect(LedgerFile.parse(raw).apply(book, 'device'), 3);
    expect(LedgerFile.parse(raw).apply(book, 'device'), 0);
    expect(book.balances.values.single, 1500);
  });

  test(
    'legacy contact can be explicitly linked and existing records are kept',
    () {
      final book = Ledger(
        people: {'asha': _person('asha', 'Asha')},
        entries: {'a': _entry('a', EntryKind.lent, 1000, 1)},
      );
      final added = LedgerFile.parse(
        _whoOwesMe({
          'asha ': [_e(2000, 5)],
          'Cy': [_e(-300, 6)],
        }),
      ).apply(book, 'device', links: {'p0': 'asha'});
      expect(added, 2);
      expect(book.people.length, 2);
      expect(book.balances['asha'], 3000);
      book.validate('device');
    },
  );

  test('files that are not backups are rejected with a clear message', () {
    expect(
      () => LedgerFile.parse('not json'),
      throwsA(isA<ImportFormatException>()),
    );
    expect(
      () => LedgerFile.parse('{"people": []}'),
      throwsA(isA<ImportFormatException>()),
    );
  });
  test('encrypted restore keeps same-name contacts, exact notes, dates and balances', () async {
    final source = Ledger();
    for (final (i, id) in ['one', 'two'].indexed) {
      source.people[id] = _person(id, 'Rahul').copyWith(phone: '000${i + 1}');
      source.entries[id] = LedgerEntry(
        id: id,
        personId: id,
        kind: i == 0 ? EntryKind.lent : EntryKind.received,
        amountPaise: 50000,
        date: DateTime(2026, 1, 1, 0, 0, 0, 21, 34),
        note: i == 0 ? ' dinner ' : 'Settlement',
        splitGroupId: i == 0 ? 'group' : null,
      );
    }
    final encrypted = await BackupCrypto.encrypt(
      LedgerFile.export(source),
      'pw',
      iterations: 1000,
    );
    final plan = LedgerFile.parse(await BackupCrypto.decrypt(encrypted, 'pw'));
    final restored = Ledger();
    expect(plan.apply(restored, 'device'), 2);
    expect(restored.toJson(), source.toJson());
    expect(restored.balances, {'one': 50000, 'two': -50000});
    restored.people['one'] = restored.people['one']!.copyWith(name: 'Renamed');
    expect(plan.apply(restored, 'device'), 0);
    expect(restored.people['one']!.name, 'Renamed');
    expect(restored.balances, source.balances);
  });

  test('merge explicitly chooses edited transactions; full restore replaces local records', () {
    final source = Ledger(
      people: {'asha': _person('asha', 'Old name')},
      entries: {'a': _entry('a', EntryKind.lent, 9000, 2)},
    );
    final local = source.copy();
    local.people['asha'] = local.people['asha']!.copyWith(name: 'New name');
    local.people['other'] = _person('other', 'Old name');
    local.entries['a'] = _entry('a', EntryKind.borrowed, 3000, 1);
    final plan = LedgerFile.parse(LedgerFile.export(source));
    final kept = plan.preview(local, 'device');
    expect(kept.conflicts.keys, ['a']);
    expect(kept.book.balances['asha'], -3000);
    final chosen = plan.preview(local, 'device', useIncoming: {'a'});
    expect(chosen.updated, 1);
    expect(chosen.book.balances['asha'], 9000);
    expect(chosen.book.people['asha']!.name, 'New name');
    expect(local.balances['asha'], -3000);
    expect(
      plan.preview(local, 'device', replace: true).book.toJson(),
      source.toJson(),
    );
  });

  test('invalid or incomplete rows, duplicate IDs and unsupported versions fail before import', () {
    final valid = _whoOwesMe({
      'A': [_e(100, 1), _e(200, 2)],
    });
    for (final change in <void Function(Map)>[
      (m) => m['version'] = 3,
      (m) => m['people_ids'] = ['p0', 'lost'],
      (m) => m['map_people']['p0'].remove('events'),
      (m) => m['map_people']['p0']['id'] = 'wrong',
      (m) => m['map_people']['p0']['events'][1]['cents'] = 1.5,
      (m) => m['map_people']['p0']['events'][1]['currencyId'] = 'unknown',
      (m) => m['map_people']['p0']['events'][1]['iou_due_date'] = 'tomorrow',
      (m) {
        for (final e in m['map_people']['p0']['events']) {
          e['id'] = 'reused';
        }
      },
    ]) {
      final map = jsonDecode(valid) as Map;
      change(map);
      expect(
        () => LedgerFile.parse(jsonEncode(map)),
        throwsA(isA<ImportFormatException>()),
      );
    }
    final empty = Ledger();
    expect(
      LedgerFile.parse(LedgerFile.export(empty)).apply(empty, 'device'),
      0,
    );
  });

  test(
    'cross-contact transaction collision leaves original ledger untouched',
    () {
      final source = Ledger(
        people: {'asha': _person('asha', 'Shared')},
        entries: {'a': _entry('a', EntryKind.lent, 1000, 1)},
      );
      final local = Ledger(
        people: {'b': _person('b', 'Shared')},
        entries: {
          'a': LedgerEntry(
            id: 'a',
            personId: 'b',
            kind: EntryKind.lent,
            amountPaise: 20,
            date: DateTime(2026),
          ),
        },
      );
      final before = local.toJson();
      expect(
        () =>
            LedgerFile.parse(LedgerFile.export(source)).apply(local, 'device'),
        throwsA(isA<ImportFormatException>()),
      );
      expect(local.toJson(), before);
    },
  );

  test('a date without a time matches any time on that day', () {
    ImportEvent parse(String iouDate, DateTime time) => LedgerFile.parse(
      _whoOwesMe({
        'Asha': [
          {..._e(100, time.millisecondsSinceEpoch), 'iou_date': iouDate},
        ],
      }),
    ).people.single.events.single;

    final evening = DateTime.utc(2026, 3, 1, 18, 45);
    expect(parse('2026-03-01T00:00:00.000Z', evening).date.toUtc(), evening);
    final local = DateTime(2026, 3, 1, 23, 15);
    expect(parse('2026-03-01', local).date, local);
    // An exact date keeps its microseconds.
    final exact = DateTime.utc(2026, 3, 1, 18, 45, 0, 0, 7);
    expect(parse(exact.toIso8601String(), evening).date.toUtc(), exact);

    for (final other in ['2026-02-26', '2026-03-04T18:45:00.000Z']) {
      expect(
        () => parse(other, evening),
        throwsA(isA<ImportFormatException>()),
      );
    }
  });

  test('extra byte order marks in a backup file are ignored', () async {
    final file = _whoOwesMe({
      'Asha': [_e(100, 1000)],
    });
    expect(LedgerFile.parse('\uFEFF\uFEFF \uFEFF$file\uFEFF').entryCount, 1);

    final locked = await BackupCrypto.encrypt(file, 'secret', iterations: 10);
    final marked = '\uFEFF{\uFEFF${locked.substring(1)}';
    expect(BackupCrypto.isEncrypted(marked), isTrue);
    expect(await BackupCrypto.decrypt(marked, 'secret'), file);
  });
}

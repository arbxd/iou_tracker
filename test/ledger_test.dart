import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('backups from older versions are adopted into the device ledger', () {
    final person = Person(
      id: 'Asha',
      userId: 'google-id',
      name: 'Asha',
      avatarColorIndex: 0,
      createdAt: DateTime(2026),
    );
    final old = Ledger(
      people: {'Asha': person},
      entries: {
        'e': LedgerEntry(
          id: 'e',
          personId: 'Asha',
          kind: EntryKind.lent,
          amountPaise: 5000,
          date: DateTime(2026),
        ),
      },
    );
    final json = {
      ...old.toJson(),
      'imported': ['who-owes-me:1'],
      'copied_accounts': ['email'],
    };
    expect(() => Ledger.fromJson(json, 'device'), throwsFormatException);
    final adopted = Ledger.fromJson(json, 'device', adopt: true);
    expect(adopted.people['Asha']!.userId, 'device');
    expect(adopted.balances, {'Asha': 5000});
    // Older readers still require these keys.
    expect(adopted.toJson(), containsPair('imported', isEmpty));
    expect(adopted.toJson(), containsPair('copied_accounts', isEmpty));
  });

  test(
    'same-device accounts are isolated and a stale tab cannot lose newer edits',
    () async {
      final db = newDatabaseFactoryMemory().openDatabase('accounts');
      final a = LocalLedgerStore('a', database: db);
      final b = LocalLedgerStore('b', database: db);
      final otherTab = LocalLedgerStore('a', database: db);
      final asha = Person(
        id: 'p',
        userId: 'a',
        name: 'Asha',
        avatarColorIndex: 0,
        createdAt: DateTime(2026),
      );
      await a.save(
        'empty',
        LedgerSnapshot(Ledger(people: {'p': asha}), 'first'),
      );
      expect((await otherTab.read()).book.people.keys, ['p']);
      expect((await b.read()).book.people, isEmpty);
      await expectLater(
        otherTab.save('empty', LedgerSnapshot(Ledger(), 'outdated')),
        throwsA(isA<LedgerChanged>()),
      );
      expect((await a.read()).version, 'first');
      await (await db).close();
    },
  );
  test('metadata-only backup changes also invalidate stale writers', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('tabs');
    addTearDown(db.close);
    final a = LocalLedgerStore('device', database: Future.value(db));
    final b = LocalLedgerStore('device', database: Future.value(db));
    await a.save('empty', LedgerSnapshot(Ledger(), 'v1'));
    final stale = await b.read();
    await a.save('v1', LedgerSnapshot(Ledger(), 'v1', backedUpVersion: 'v1'));
    await expectLater(
      b.save(stale.version, LedgerSnapshot(Ledger(), 'v2')),
      throwsA(isA<LedgerChanged>()),
    );
    expect((await b.read()).backedUpVersion, 'v1');
  });
}

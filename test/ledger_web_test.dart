@TestOn('browser')
library;

import 'package:test/test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:sembast_web/sembast_web.dart';

void main() {
  test(
    'Device ledger survives reopening IndexedDB, isolated by account',
    () async {
      final name = 'iou-test-${DateTime.now().microsecondsSinceEpoch}';
      var db = await databaseFactoryWeb.openDatabase(name);
      try {
        await LocalLedgerStore('first', database: Future.value(db)).save(
          'empty',
          LedgerSnapshot(
            Ledger(
              people: {
                'p': Person(
                  id: 'p',
                  userId: 'first',
                  name: 'Asha',
                  avatarColorIndex: 0,
                  createdAt: DateTime(2026),
                ),
              },
            ),
            'revision',
            backedUpVersion: 'backup',
          ),
        );
        await db.close();
        db = await databaseFactoryWeb.openDatabase(name);
        final saved = await LocalLedgerStore(
          'first',
          database: Future.value(db),
        ).read();
        expect(saved.book.people.keys, ['p']);
        expect(saved.backedUpVersion, 'backup');
        final other = await LocalLedgerStore(
          'second',
          database: Future.value(db),
        ).read();
        expect(other.version, 'empty');
        expect(other.book.people, isEmpty);
      } finally {
        await db.close();
        await databaseFactoryWeb.deleteDatabase(name);
      }
    },
  );
}

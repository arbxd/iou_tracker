@TestOn('browser')
library;

import 'package:test/test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:sembast_web/sembast_web.dart';

void main() {
  test('Google ledger survives reopening IndexedDB, isolated by account',
      () async {
    final name = 'iou-test-${DateTime.now().microsecondsSinceEpoch}';
    var db = await databaseFactoryWeb.openDatabase(name);
    try {
      await LocalLedgerStore('first', database: Future.value(db)).save(
          'empty',
          LedgerSnapshot(Ledger(imported: {'event'}), 'revision',
              backedUpVersion: 'backup'));
      await db.close();
      db = await databaseFactoryWeb.openDatabase(name);
      final saved =
          await LocalLedgerStore('first', database: Future.value(db)).read();
      expect(saved.book.imported, {'event'});
      expect(saved.backedUpVersion, 'backup');
      final other =
          await LocalLedgerStore('second', database: Future.value(db)).read();
      expect(other.version, 'empty');
      expect(other.book.imported, isEmpty);
    } finally {
      await db.close();
      await databaseFactoryWeb.deleteDatabase(name);
    }
  });
}

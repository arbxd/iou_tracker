import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/expense_split.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:sembast/sembast_io.dart';

/// The on-disk database Android and desktop use, opened fresh each time as
/// if the app had been closed and started again.
Future<(LedgerController, Database)> start(String path) async {
  final db = await databaseFactoryIo.openDatabase(path);
  final controller = LedgerController(
    LocalLedgerStore('device', database: Future.value(db)),
  );
  await controller.refresh();
  return (controller, db);
}

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('iou_persist'));
  tearDown(() => dir.delete(recursive: true));

  test('everything entered is there after a restart', () async {
    final path = '${dir.path}/ledger.db';
    var (app, db) = await start(path);
    final asha = await app.addPerson(name: ' Asha ', avatarColorIndex: 0);
    final ravi = await app.addPerson(
      name: 'Ravi',
      phone: '+91 98765 43210',
      avatarColorIndex: 1,
    );
    await app.change(
      (b) => b.entries['e1'] = LedgerEntry(
        id: 'e1',
        personId: asha.id,
        kind: EntryKind.lent,
        amountPaise: 125050,
        date: DateTime(2026, 3, 4, 18, 30),
        note: 'Dinner ₹ and "quotes"',
        dueDate: DateTime(2026, 4, 1),
      ),
    );
    final cab = ExpenseSplit.equal('100', {asha.id, ravi.id}, includeMe: true);
    await app.splitExpense('Cab', cab);
    final before = app.book.toJson();
    app.dispose();
    await db.close();

    (app, db) = await start(path);
    expect(app.loadError, isNull);
    expect(app.book.toJson(), before);
    expect(app.book.people[ravi.id]!.phone, '+91 98765 43210');
    expect(app.book.balances[asha.id], 125050 + cab.owedShares[asha.id]!);
    expect(cab.owedShares.values.fold(0, (a, b) => a + b) + cab.myPaise, 10000);
    expect(app.book.entries['e1']!.note, 'Dinner ₹ and "quotes"');
    app.dispose();
    await db.close();
  });

  test('rapid entries are all saved, none lost or duplicated', () async {
    final path = '${dir.path}/ledger.db';
    var (app, db) = await start(path);
    final p = await app.addPerson(name: 'Asha', avatarColorIndex: 0);
    // Fired without waiting, like repeated taps: the lock runs them in turn.
    await Future.wait([
      for (var i = 0; i < 50; i++)
        app.change(
          (b) => b.entries['r$i'] = LedgerEntry(
            id: 'r$i',
            personId: p.id,
            kind: EntryKind.lent,
            amountPaise: 100,
            date: DateTime(2026),
          ),
        ),
    ]);
    expect(app.book.entries, hasLength(50));
    app.dispose();
    await db.close();

    (app, db) = await start(path);
    expect(app.book.entries, hasLength(50));
    expect(app.book.balances[p.id], 5000);
    app.dispose();
    await db.close();
  });
}

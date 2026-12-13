// Ledger performance benchmark. Not part of the normal test run (it lives
// outside test/). Run with:
//   flutter test benchmark/ledger_benchmark_test.dart --reporter expanded
// Prints the median of several runs per operation for 1k, 10k and 50k
// transactions spread across 200 people. Uses an on-disk Sembast database,
// as the app does on Android and desktop.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/dashboard/dashboard_screen.dart';
import 'package:iou_tracker/screens/history/transaction_history_screen.dart';
import 'package:iou_tracker/services/encrypted_database.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_encryption.dart';
import 'package:iou_tracker/services/ledger_file.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:iou_tracker/widgets/balance_chart.dart';
import 'package:sembast/sembast_io.dart';

const owner = 'bench';

Ledger makeLedger(int count, {int people = 200}) {
  final rng = Random(42);
  final book = Ledger();
  for (var i = 0; i < people; i++) {
    book.people['p$i'] = Person(
      id: 'p$i',
      userId: owner,
      name: 'Person number $i',
      phone: i.isEven ? '+91 98765 ${i.toString().padLeft(5, '0')}' : null,
      avatarColorIndex: i % 12,
      createdAt: DateTime(2020),
    );
  }
  final start = DateTime(2020).millisecondsSinceEpoch;
  for (var i = 0; i < count; i++) {
    final id = 'e${i.toString().padLeft(6, '0')}';
    book.entries[id] = LedgerEntry(
      id: id,
      personId: 'p${rng.nextInt(people)}',
      kind: EntryKind.values[rng.nextInt(4)],
      amountPaise: 100 + rng.nextInt(5000000),
      date: DateTime.fromMillisecondsSinceEpoch(
        start + rng.nextInt(6 * 365 * 86400) * 1000,
      ),
      note: i % 3 == 0 ? null : 'Dinner and cab number $i',
      dueDate: i % 10 == 0 ? DateTime(2027) : null,
      splitGroupId: i % 7 == 0 ? 'g${i ~/ 7}' : null,
    );
  }
  return book;
}

/// Median wall time of [runs] calls, in milliseconds.
Future<double> time(Future<void> Function() body, {int runs = 5}) async {
  await body(); // warm-up
  final samples = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    await body();
    samples.add(sw.elapsedMicroseconds / 1000);
  }
  samples.sort();
  return samples[samples.length ~/ 2];
}

double moveMs = 0;

class _Keys implements LedgerKeyStore {
  List<int>? key;
  @override
  Future<List<int>?> read() async => key;
  @override
  Future<void> write(List<int> value) async => key = value;
}

void main() {
  test('ledger benchmark', () async {
    final rows = <String>[];
    void report(int n, String op, double ms) {
      final line =
          '${n.toString().padLeft(6)}  ${op.padRight(34)} '
          '${ms.toStringAsFixed(2).padLeft(10)} ms';
      rows.add(line);
      // ignore: avoid_print
      print(line);
    }

    for (final n in [1000, 10000, 50000]) {
      final book = makeLedger(n);
      final dir = await Directory.systemTemp.createTemp('iou_bench');
      final db = await databaseFactoryIo.openDatabase('${dir.path}/b.db');
      final store = LocalLedgerStore(owner, database: Future.value(db));
      await store.save('empty', LedgerSnapshot(book, 'v0'));
      final ledger = LedgerController(store);
      await ledger.refresh();
      var nextId = 0;

      report(
        n,
        'load (read + parse)',
        await time(() async {
          await store.read();
        }),
      );
      report(
        n,
        'add one transaction (save)',
        await time(() async {
          await ledger.change((b) {
            final id = 'new${nextId++}';
            b.entries[id] = LedgerEntry(
              id: id,
              personId: 'p1',
              kind: EntryKind.lent,
              amountPaise: 500,
              date: DateTime(2026),
            );
          });
        }),
      );
      final b = ledger.book;
      report(n, 'balances (all people)', await time(() async => b.balances));
      report(n, 'history() all, sorted', await time(() async => b.history()));
      report(n, 'history(person)', await time(() async => b.history('p1')));
      report(
        n,
        'dashboard data',
        await time(() async {
          b.history();
          b.balances;
          overdueBalances(b, DateTime(2026, 6));
        }),
      );
      final all = b.history();
      report(
        n,
        'search "dinner 4"',
        await time(() async {
          filterHistory(all, b.people, query: 'dinner 4');
        }),
      );
      report(
        n,
        'search amount "12"',
        await time(() async {
          filterHistory(all, b.people, query: '12');
        }),
      );
      final mine = b.history('p1');
      report(
        n,
        'balance chart series (person)',
        await time(() async => balanceSeries(mine, DateTime(2026, 6))),
      );
      String? exported;
      report(
        n,
        'export file',
        await time(() async {
          exported = LedgerFile.export(b);
        }),
      );
      report(
        n,
        'import parse + preview (replace)',
        await time(() async {
          LedgerFile.parse(exported!).preview(Ledger(), owner, replace: true);
        }),
      );
      report(
        n,
        'jsonEncode whole ledger',
        await time(() async {
          jsonEncode(b.toJson());
        }),
      );
      final size = await File('${dir.path}/b.db').length();
      rows.add(
        '$n  db file after ${nextId + 1} saves: '
        '${(size / 1024 / 1024).toStringAsFixed(1)} MB',
      );
      // ignore: avoid_print
      print(rows.last);
      ledger.dispose();
      await db.close();

      report(
        n,
        'open database (start-up)',
        await time(() async {
          await (await databaseFactoryIo.openDatabase('${dir.path}/b.db'))
              .close();
        }),
      );

      // The same ledger encrypted, as the app stores it on Android.
      final codec = ledgerCodec(newLedgerKey());
      final encPath = '${dir.path}/e.db';
      final edb = await databaseFactoryIo.openDatabase(encPath, codec: codec);
      final estore = LocalLedgerStore(owner, database: Future.value(edb));
      await estore.save('empty', LedgerSnapshot(book, 'v0'));
      final eledger = LedgerController(estore);
      await eledger.refresh();
      report(
        n,
        'encrypted: load (read + parse)',
        await time(() async {
          await estore.read();
        }),
      );
      report(
        n,
        'encrypted: add one transaction',
        await time(() async {
          await eledger.change((b) {
            final id = 'new${nextId++}';
            b.entries[id] = LedgerEntry(
              id: id,
              personId: 'p1',
              kind: EntryKind.lent,
              amountPaise: 500,
              date: DateTime(2026),
            );
          });
        }),
      );
      eledger.dispose();
      await edb.close();
      report(
        n,
        'encrypted: open database',
        await time(() async {
          await (await databaseFactoryIo.openDatabase(
            encPath,
            codec: codec,
          )).close();
        }),
      );
      report(
        n,
        'one-time move to encrypted',
        await time(runs: 3, () async {
          final move = await Directory.systemTemp.createTemp('iou_move');
          final plainDb = await databaseFactoryIo.openDatabase(
            '${move.path}/$plainLedgerFile',
          );
          await LocalLedgerStore(
            owner,
            database: Future.value(plainDb),
          ).save('empty', LedgerSnapshot(book, 'v0'));
          await plainDb.close();
          final watch = Stopwatch()..start();
          await (await openEncryptedLedger(move.path, _Keys())).close();
          watch.stop();
          moveMs = watch.elapsedMicroseconds / 1000;
          await move.delete(recursive: true);
        }),
      );
      rows.add(
        '$n  (move itself, excluding setup: '
        '${moveMs.toStringAsFixed(0)} ms)',
      );
      // ignore: avoid_print
      print(rows.last);
      await dir.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}

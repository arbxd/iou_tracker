import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/encrypted_database.dart';
import 'package:iou_tracker/services/ledger_encryption.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:path/path.dart' as path;
import 'package:sembast/sembast_io.dart';

class _Keys implements LedgerKeyStore {
  List<int>? key;
  bool failRead = false;
  bool failWrite = false;
  bool forget = false;

  @override
  Future<List<int>?> read() async {
    if (failRead) throw StateError('keystore unavailable');
    return key;
  }

  @override
  Future<void> write(List<int> value) async {
    if (failWrite) throw StateError('keystore unavailable');
    if (!forget) key = value;
  }
}

Ledger _book() => Ledger()
  ..people['p1'] = Person(
    id: 'p1',
    userId: 'device',
    name: 'Asha',
    avatarColorIndex: 0,
    createdAt: DateTime(2026, 11, 1),
  )
  ..entries['e1'] = LedgerEntry(
    id: 'e1',
    personId: 'p1',
    amountPaise: 125050,
    kind: EntryKind.lent,
    note: 'Rent share',
    date: DateTime(2026, 12, 1),
  );

Future<void> _savePlain(String dir) async {
  final db = await databaseFactoryIo.openDatabase(
    path.join(dir, plainLedgerFile),
  );
  await LocalLedgerStore(
    'device',
    database: Future.value(db),
  ).save('empty', LedgerSnapshot(_book(), 'v1'));
  await db.close();
}

Future<LedgerSnapshot> _read(Database db) =>
    LocalLedgerStore('device', database: Future.value(db)).read();

void main() {
  late Directory dir;
  late _Keys keys;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('iou_enc_');
    keys = _Keys();
    unreadableLedgerSetAside.value = false;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  bool exists(String name) => File(path.join(dir.path, name)).existsSync();
  String raw(String name) => File(path.join(dir.path, name)).readAsStringSync();

  test('moves an unencrypted ledger into an encrypted file', () async {
    await _savePlain(dir.path);

    final db = await openEncryptedLedger(dir.path, keys);
    final snapshot = await _read(db);
    await db.close();

    expect(snapshot.version, 'v1');
    expect(snapshot.book.toJson(), _book().toJson());
    expect(exists(plainLedgerFile), isFalse);
    expect(exists('$encryptedLedgerFile.tmp'), isFalse);
    expect(raw(encryptedLedgerFile), isNot(contains('Asha')));
    expect(raw(encryptedLedgerFile), isNot(contains('Rent share')));
    expect(keys.key, hasLength(32));

    // And it opens again on the next launch with the same key.
    final again = await openEncryptedLedger(dir.path, keys);
    expect((await _read(again)).book.toJson(), _book().toJson());
    await again.close();
  });

  test('a fresh install starts encrypted', () async {
    final db = await openEncryptedLedger(dir.path, keys);
    await LocalLedgerStore(
      'device',
      database: Future.value(db),
    ).save('empty', LedgerSnapshot(_book(), 'v1'));
    await db.close();

    expect(exists(plainLedgerFile), isFalse);
    expect(raw(encryptedLedgerFile), isNot(contains('Asha')));
  });

  test('keeps the unencrypted ledger when the key cannot be saved', () async {
    await _savePlain(dir.path);
    keys.failWrite = true;

    final db = await openEncryptedLedger(dir.path, keys);
    expect((await _read(db)).book.toJson(), _book().toJson());
    await db.close();
    expect(exists(plainLedgerFile), isTrue);
    expect(exists(encryptedLedgerFile), isFalse);
  });

  test('keeps the unencrypted ledger when the key does not persist', () async {
    await _savePlain(dir.path);
    keys.forget = true;

    final db = await openEncryptedLedger(dir.path, keys);
    expect((await _read(db)).version, 'v1');
    await db.close();
    expect(exists(plainLedgerFile), isTrue);
    expect(exists(encryptedLedgerFile), isFalse);
  });

  test('rolls back a failed move and retries it next launch', () async {
    await _savePlain(dir.path);
    // A directory in the way makes writing the encrypted copy fail.
    Directory(path.join(dir.path, '$encryptedLedgerFile.tmp')).createSync();
    File(path.join(dir.path, '$encryptedLedgerFile.tmp', 'blocker'))
        .writeAsStringSync('x');

    final db = await openEncryptedLedger(dir.path, keys);
    expect((await _read(db)).book.toJson(), _book().toJson());
    await db.close();
    expect(exists(plainLedgerFile), isTrue);
    expect(exists(encryptedLedgerFile), isFalse);

    Directory(path.join(dir.path, '$encryptedLedgerFile.tmp'))
        .deleteSync(recursive: true);
    final retried = await openEncryptedLedger(dir.path, keys);
    expect((await _read(retried)).book.toJson(), _book().toJson());
    await retried.close();
    expect(exists(plainLedgerFile), isFalse);
    expect(exists(encryptedLedgerFile), isTrue);
  });

  test(
    'an unavailable key store leaves the unencrypted ledger in use',
    () async {
      await _savePlain(dir.path);
      keys.failRead = true;

      final db = await openEncryptedLedger(dir.path, keys);
      expect((await _read(db)).version, 'v1');
      await db.close();
      expect(exists(plainLedgerFile), isTrue);
    },
  );

  test('never sets the encrypted ledger aside over a key read error', () async {
    await _savePlain(dir.path);
    (await openEncryptedLedger(dir.path, keys)).close();
    keys.failRead = true;

    await expectLater(openEncryptedLedger(dir.path, keys), throwsStateError);
    expect(exists(encryptedLedgerFile), isTrue);
    expect(unreadableLedgerSetAside.value, isFalse);
  });

  test('a lost key sets the ledger aside instead of deleting it', () async {
    await _savePlain(dir.path);
    await (await openEncryptedLedger(dir.path, keys)).close();
    keys.key = newLedgerKey();

    final db = await openEncryptedLedger(
      dir.path,
      keys,
      now: () => DateTime.fromMillisecondsSinceEpoch(42),
    );
    expect((await _read(db)).version, 'empty');
    await db.close();
    expect(unreadableLedgerSetAside.value, isTrue);
    expect(exists('$encryptedLedgerFile.unreadable-42'), isTrue);
  });

  test(
    'two launches at once create one key and move the ledger once',
    () async {
      await _savePlain(dir.path);
      final running = <int>[0, 0]; // now, most at once
      Future<Database> launch() async {
        final slow = _SlowKeys(keys, running);
        return openEncryptedLedger(dir.path, slow);
      }

      final dbs = await Future.wait([launch(), launch(), launch()]);
      expect(running[1], 1, reason: 'one at a time');
      for (final db in dbs) {
        expect((await _read(db)).book.toJson(), _book().toJson());
      }
      await dbs.first.close();
      expect(unreadableLedgerSetAside.value, isFalse);
      expect(exists(plainLedgerFile), isFalse);
      expect(exists(ledgerLockFile), isFalse);
    },
  );

  test('a lock left behind by a crash is taken over', () async {
    final lock = File(path.join(dir.path, ledgerLockFile))..createSync();
    lock.setLastModifiedSync(
      DateTime.now().subtract(const Duration(minutes: 1)),
    );
    await _savePlain(dir.path);
    final db = await openEncryptedLedger(dir.path, keys);
    expect((await _read(db)).version, 'v1');
    await db.close();
    expect(lock.existsSync(), isFalse);
  });

  test('a fresh lock is waited for, and released after a failure', () async {
    final lock = File(path.join(dir.path, ledgerLockFile))..createSync();
    var entered = false;
    final waiting = withLockFile(lock, () async {
      entered = true;
      throw StateError('failed inside');
    });
    final failed = expectLater(waiting, throwsStateError);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(entered, isFalse);
    lock.deleteSync();
    await failed;
    expect(entered, isTrue);
    expect(lock.existsSync(), isFalse);
  });

  test('a holder that is still working keeps its lock', () async {
    final lock = File(path.join(dir.path, ledgerLockFile));
    const stale = Duration(seconds: 2);
    var first = false;
    final holding = withLockFile(lock, () async {
      await Future<void>.delayed(stale * 2);
      first = true;
    }, staleAfter: stale);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await withLockFile(lock, () async {
      expect(first, isTrue, reason: 'waited for the first to finish');
    }, staleAfter: stale);
    await holding;
  });
}

/// Records how many launches use the key store at the same time.
class _SlowKeys implements LedgerKeyStore {
  _SlowKeys(this.keys, this.running);
  final LedgerKeyStore keys;
  final List<int> running;

  Future<T> _slowly<T>(Future<T> Function() action) async {
    running[0]++;
    if (running[0] > running[1]) running[1] = running[0];
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final result = await action();
    running[0]--;
    return result;
  }

  @override
  Future<List<int>?> read() => _slowly(keys.read);
  @override
  Future<void> write(List<int> key) => _slowly(() => keys.write(key));
}

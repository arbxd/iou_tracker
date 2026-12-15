@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:test/test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/ledger_vault.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:sembast_web/sembast_web.dart';
import 'package:web/web.dart' as web;

class _Record implements VaultRecordStore {
  String? value;
  @override
  String? read() => value;
  @override
  void write(String? next) => value = next;
}

void main() {
  test('An unencrypted web ledger moves into an encrypted database', () async {
    final factory = databaseFactoryWeb;
    await factory.deleteDatabase(LedgerVault.plainName);
    final plain = await factory.openDatabase(LedgerVault.plainName);
    final person = Person(
      id: 'p',
      userId: 'device',
      name: 'Asha',
      avatarColorIndex: 0,
      createdAt: DateTime(2026),
    );
    await LocalLedgerStore('device', database: Future.value(plain)).save(
      'empty',
      LedgerSnapshot(Ledger(people: {'p': person}), 'v1', backedUpVersion: 'b'),
    );
    await plain.close();

    final record = _Record();
    final vault = LedgerVault(factory, record);
    await vault.create('correct horse');
    final db = await vault.database;
    final moved = await LocalLedgerStore(
      'device',
      database: vault.database,
    ).read();
    expect(moved.version, 'v1');
    expect(moved.backedUpVersion, 'b');
    expect(moved.book.people['p']!.name, 'Asha');
    await db.close();

    // The old copy is gone; what is stored does not contain the name.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(await factory.databaseExists(LedgerVault.plainName), isFalse);
    final name = (jsonDecode(record.value!) as Map)['database'] as String;
    expect(await _rawContents(name), isNot(contains('Asha')));
    expect(record.value, isNot(contains('correct horse')));

    // A later visit needs the same passphrase.
    final later = LedgerVault(factory, record);
    await expectLater(
      later.unlock('wrong horse'),
      throwsA(isA<WrongPassphrase>()),
    );
    expect(later.isOpen, isFalse);
    await later.unlock('correct horse');
    final again = await LocalLedgerStore(
      'device',
      database: later.database,
    ).read();
    expect(again.version, 'v1');
    await (await later.database).close();
    await factory.deleteDatabase(name);
  });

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

@JS('JSON.stringify')
external String _stringify(JSAny? value);

/// Every value in the IndexedDB database [name], as stored.
Future<String> _rawContents(String name) async {
  Future<JSAny?> done(web.IDBRequest request) {
    final completer = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) {
      completer.complete(request.result);
    }).toJS;
    request.onerror = ((web.Event _) {
      completer.completeError(StateError('IndexedDB read failed'));
    }).toJS;
    return completer.future;
  }

  final db = (await done(web.window.indexedDB.open(name))) as web.IDBDatabase;
  final out = StringBuffer();
  for (var i = 0; i < db.objectStoreNames.length; i++) {
    final store = db.objectStoreNames.item(i)!;
    final rows = await done(
      db.transaction(store.toJS, 'readonly').objectStore(store).getAll(),
    );
    out.write(_stringify(rows));
  }
  db.close();
  expect(out.toString(), contains('sembast'), reason: 'read the real data');
  return out.toString();
}

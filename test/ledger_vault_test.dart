import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/ledger_vault.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:iou_tracker/widgets/vault_gate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

class MemoryRecord implements VaultRecordStore {
  String? value;
  bool failWrite = false;
  @override
  String? read() => value;
  @override
  void write(String? next) {
    if (failWrite) throw StateError('storage full');
    value = next;
  }
}

Ledger _book() => Ledger()
  ..people['p1'] = Person(
    id: 'p1',
    userId: 'device',
    name: 'Asha',
    avatarColorIndex: 0,
    createdAt: DateTime(2026, 11, 1),
  );

void main() {
  late DatabaseFactory factory;
  late MemoryRecord record;
  setUp(() {
    factory = newDatabaseFactoryMemory();
    record = MemoryRecord();
  });

  LedgerVault vault() => LedgerVault(factory, record, iterations: 10);

  testWidgets('first use asks for a matching passphrase, later uses for it', (
    tester,
  ) async {
    Future<void> pump(LedgerVault v) => tester.pumpWidget(
      MaterialApp(
        home: VaultGate(key: UniqueKey(), vault: v, child: const Text('Home')),
      ),
    );
    Future<void> tap(String text) async {
      await tester.runAsync(() async {
        await tester.tap(find.text(text));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
    }

    await pump(vault());
    expect(find.text('Protect your ledger'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'short');
    await tap('Encrypt and continue');
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await tester.enterText(fields.at(0), 'correct horse');
    await tester.enterText(fields.at(1), 'correct house');
    await tap('Encrypt and continue');
    expect(find.text('The passphrases do not match.'), findsOneWidget);
    expect(record.value, isNull);
    await tester.enterText(fields.at(1), 'correct horse');
    await tap('Encrypt and continue');
    expect(find.text('Home'), findsOneWidget);

    await pump(vault());
    expect(find.text('Unlock your ledger'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'wrong horse');
    await tap('Unlock');
    expect(find.textContaining('not right'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'correct horse');
    await tap('Unlock');
    expect(find.text('Home'), findsOneWidget);
  });

  test('erasing a forgotten ledger allows a new passphrase', () async {
    final first = vault();
    await first.create('correct horse');
    final db = await first.database;
    await LocalLedgerStore(
      'device',
      database: Future.value(db),
    ).save('empty', LedgerSnapshot(_book(), 'v1'));
    await expectLater(first.erase(), throwsStateError);
    await db.close();

    await vault().erase();
    final next = vault();
    expect(next.isSetUp, isFalse);
    await next.create('battery staple');
    final read = await LocalLedgerStore(
      'device',
      database: next.database,
    ).read();
    expect(read.version, 'empty');
  });

  test('two tabs setting a passphrase at once: only one wins', () async {
    final tabs = {'correct horse': vault(), 'battery staple': vault()};
    final rejected = <String>[];
    await Future.wait([
      for (final MapEntry(key: passphrase, value: tab) in tabs.entries)
        tab.create(passphrase).onError<VaultAlreadySetUp>((_, _) {
          rejected.add(passphrase);
        }),
    ]);
    expect(rejected, hasLength(1));
    expect(tabs[rejected.single]!.isOpen, isFalse);
    await tabs[rejected.single]!.unlock(
      tabs.keys.singleWhere((p) => p != rejected.single),
    );
  });

  test('a failed move leaves the unencrypted ledger in place', () async {
    final plain = await factory.openDatabase(LedgerVault.plainName);
    await LocalLedgerStore(
      'device',
      database: Future.value(plain),
    ).save('empty', LedgerSnapshot(_book(), 'v1'));
    await plain.close();

    record.failWrite = true;
    final failing = vault();
    await expectLater(failing.create('correct horse'), throwsStateError);
    expect(failing.isOpen, isFalse);
    expect(await factory.databaseExists(LedgerVault.plainName), isTrue);

    record.failWrite = false;
    final retried = vault();
    await retried.create('correct horse');
    final read = await LocalLedgerStore(
      'device',
      database: retried.database,
    ).read();
    expect(read.book.people['p1']!.name, 'Asha');
    await Future<void>.delayed(Duration.zero);
    expect(await factory.databaseExists(LedgerVault.plainName), isFalse);
  });

  test('verify accepts only the passphrase that opened the ledger', () async {
    final v = vault();
    expect(await v.verify('correct horse'), isFalse, reason: 'not open yet');
    await v.create('correct horse');
    expect(await v.verify('correct horse'), isTrue);
    expect(await v.verify('correct house'), isFalse);
  });
}

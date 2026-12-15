import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/device_owner.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:sembast/sembast_memory.dart';

class _Unavailable extends FlutterSecureStorage {
  const _Unavailable();
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw StateError('secret store unavailable');
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('each device gets its own ID and keeps it', () async {
    final id = await loadDeviceOwner();
    expect(id, matches(RegExp(r'^device-[0-9a-f-]{36}$')));
    expect(await loadDeviceOwner(), id);

    FlutterSecureStorage.setMockInitialValues({});
    expect(await loadDeviceOwner(), isNot(id));
    expect(await loadDeviceOwner(const _Unavailable()), 'device');
  });

  group('a ledger saved under an earlier ID', () {
    late Database db;
    setUp(() async {
      db = await newDatabaseFactoryMemory().openDatabase('ledger');
    });
    tearDown(() => db.close());

    LocalLedgerStore store(String owner, {bool adopt = true}) =>
        LocalLedgerStore(owner, database: Future.value(db), adopt: adopt);

    Future<void> saveAs(String owner) => store(owner).save(
      'empty',
      LedgerSnapshot(
        Ledger(
          people: {
            'p': Person(
              id: 'p',
              userId: owner,
              name: 'Asha',
              avatarColorIndex: 0,
              createdAt: DateTime(2026),
            ),
          },
        ),
        'v1',
        backedUpVersion: 'v1',
      ),
    );

    for (final earlier in ['device', 'device-lost']) {
      test('moves from $earlier with its backup history', () async {
        await saveAs(earlier);
        final ledger = LedgerController(store('device-new'));
        addTearDown(ledger.dispose);
        await ledger.refresh();
        expect(ledger.loadError, isNull);
        expect(ledger.snapshot!.version, 'v1');
        expect(ledger.hasUnbackedChanges, isFalse);
        expect(ledger.book.people['p']!.userId, 'device-new');
        await ledger.addPerson(name: 'Bo', avatarColorIndex: 1);

        expect((await store(earlier, adopt: false).read()).version, 'empty');
        expect((await store('device-new').read()).book.people, hasLength(2));
      });
    }

    test('is left alone when this device has one, or it is not a device '
        'ledger', () async {
      await saveAs('1234567890'); // Kept per Google account before 1.0.3.
      expect((await store('device-new').read()).version, 'empty');
      await saveAs('device-new');
      await saveAs('device');
      expect((await store('device-new').read()).version, 'v1');
      expect((await store('device', adopt: false).read()).version, 'v1');
    });
  });
}

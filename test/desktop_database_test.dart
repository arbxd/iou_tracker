@TestOn('windows || linux || mac-os')
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/services/encrypted_database.dart';
import 'package:iou_tracker/services/local_db_io.dart';
import 'package:path/path.dart' as path;
import 'package:sembast/sembast_io.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'desktop ledgers are encrypted with a key in the secret store',
    () async {
      final dir = Directory.systemTemp.createTempSync('iou_desktop_');
      addTearDown(() => dir.deleteSync(recursive: true));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => dir.path,
          );
      FlutterSecureStorage.setMockInitialValues({});

      // A ledger from a version that did not encrypt on desktop.
      final record = stringMapStoreFactory.store('google').record('device');
      final plain = path.join(dir.path, plainLedgerFile);
      final old = await databaseFactoryIo.openDatabase(plain);
      await record.put(old, {'note': 'Asha owes rent'});
      await old.close();

      final db = await openLedgerDatabase();
      expect(await record.get(db), {'note': 'Asha owes rent'});
      await db.close();

      expect(File(plain).existsSync(), isFalse);
      final stored = File(path.join(dir.path, encryptedLedgerFile));
      expect(stored.readAsStringSync(), isNot(contains('Asha')));
      expect(await const FlutterSecureStorage().readAll(), hasLength(1));
    },
  );
}

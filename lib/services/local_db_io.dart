import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

import 'encrypted_database.dart';
import 'ledger_encryption.dart';
import 'ledger_vault.dart';

/// Only the web needs a passphrase.
LedgerVault? get ledgerVault => null;

Future<Database> openLedgerDatabase() async {
  final directory = await getApplicationSupportDirectory();
  // The key lives in the platform's secret store (see secure_storage.dart).
  if (Platform.isAndroid ||
      Platform.isMacOS ||
      Platform.isLinux ||
      Platform.isWindows) {
    return openEncryptedLedger(directory.path, SecureLedgerKeyStore());
  }
  return databaseFactoryIo.openDatabase(
    path.join(directory.path, plainLedgerFile),
  );
}

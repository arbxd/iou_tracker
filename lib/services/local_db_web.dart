import 'package:sembast_web/sembast_web.dart';
import 'package:web/web.dart' as web;

import 'ledger_vault.dart';

class _LocalStorageRecord implements VaultRecordStore {
  static const _name = 'iou_ledger_vault';

  @override
  String? read() => web.window.localStorage.getItem(_name);

  @override
  void write(String? value) => value == null
      ? web.window.localStorage.removeItem(_name)
      : web.window.localStorage.setItem(_name, value);
}

final _vault = LedgerVault(databaseFactoryWeb, _LocalStorageRecord());

/// The encrypted ledger in this browser. `VaultGate` asks for the passphrase.
LedgerVault? get ledgerVault => _vault;

/// Waits until the passphrase has been entered.
Future<Database> openLedgerDatabase() => _vault.database;

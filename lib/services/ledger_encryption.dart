import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

export 'ledger_codec.dart';

/// Set when an encrypted ledger was found that this device can no longer
/// unlock (its key is gone). The file is kept, renamed, and the app starts
/// empty so the owner can restore a backup.
final ValueNotifier<bool> unreadableLedgerSetAside = ValueNotifier(false);

/// Where the database key lives. On Android it is the Keystore-backed
/// [SecureLedgerKeyStore]; tests use an in-memory fake.
abstract class LedgerKeyStore {
  /// The saved key, or null when none has been saved yet. Throws when the
  /// platform store cannot be read, which is not the same as "no key".
  Future<List<int>?> read();
  Future<void> write(List<int> key);
}

class SecureLedgerKeyStore implements LedgerKeyStore {
  SecureLedgerKeyStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            // Never wipe the store on a read error: losing this key would
            // make the ledger unreadable. Errors are handled by the caller.
            aOptions: AndroidOptions(resetOnError: false),
          );

  static const _name = 'ledger_db_key_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<List<int>?> read() async {
    final value = await _storage.read(key: _name);
    return value == null ? null : base64.decode(value);
  }

  @override
  Future<void> write(List<int> key) =>
      _storage.write(key: _name, value: base64.encode(key));
}

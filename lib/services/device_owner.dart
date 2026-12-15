import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import 'local_ledger_store.dart';
import 'secure_storage.dart';

/// This device's own ID, made on first launch, which owns its ledger.
///
/// Falls back to the name every device used before when the secret store
/// cannot keep an ID; the ledger is found under either (see
/// [LocalLedgerStore.adopt]).
Future<String> loadDeviceOwner([
  FlutterSecureStorage storage = secureStorage,
]) async {
  const name = 'device_owner_v1';
  try {
    final saved = await storage.read(key: name);
    if (saved != null) return saved;
    await storage.write(
      key: name,
      value: '$legacyDeviceOwner-${const Uuid().v4()}',
    );
    // Read it back: only an ID that is really there next time is any use,
    // and another tab may have made one at the same moment.
    return await storage.read(key: name) ?? legacyDeviceOwner;
  } catch (_) {
    return legacyDeviceOwner;
  }
}

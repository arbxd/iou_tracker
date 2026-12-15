import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The platform's own secret store: Keystore on Android, Keychain on macOS,
/// libsecret on Linux and Credential Manager on Windows.
const secureStorage = FlutterSecureStorage(
  // Never wipe the store on a read error: losing the database key would make
  // the ledger unreadable. Errors are handled by the caller.
  aOptions: AndroidOptions(resetOnError: false),
  // The login keychain. The data protection keychain needs an entitlement
  // that ties a build to a paid Apple developer profile.
  mOptions: MacOsOptions(usesDataProtectionKeychain: false),
);

import 'dart:convert';
import 'dart:math';

import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sembast/sembast.dart';

/// Set when an encrypted ledger was found that this device can no longer
/// unlock (its key is gone). The file is kept, renamed, and the app starts
/// empty so the owner can restore a backup.
final ValueNotifier<bool> unreadableLedgerSetAside = ValueNotifier(false);

/// Sembast codec that stores every record encrypted with
/// ChaCha20-Poly1305 and a 256-bit key.
///
/// The codec has to be synchronous, so the cipher runs in Dart; there
/// ChaCha20-Poly1305 is about three times faster than AES-GCM at the same
/// strength (see benchmark/README.md). Each record gets a fresh random
/// nonce. A wrong key fails the Poly1305 tag check, so Sembast reports an
/// invalid codec instead of reading garbage.
SembastCodec ledgerCodec(List<int> key) => SembastCodec(
  signature: 'iou-chacha20poly1305-v1',
  codec: _AeadJsonCodec(key),
);

class _AeadJsonCodec extends Codec<Object?, String> {
  _AeadJsonCodec(List<int> key)
    : encoder = _Encrypt(SecretKeyData(List.unmodifiable(key))),
      decoder = _Decrypt(SecretKeyData(List.unmodifiable(key))) {
    if (key.length != 32) throw ArgumentError('Expected a 256-bit key');
  }

  @override
  final Converter<Object?, String> encoder;
  @override
  final Converter<String, Object?> decoder;
}

const _cipher = DartChacha20.poly1305Aead();
const _nonceLength = 12;
const _macLength = 16;

class _Encrypt extends Converter<Object?, String> {
  const _Encrypt(this.key);
  final SecretKeyData key;

  @override
  String convert(Object? input) {
    final box = _cipher.encryptSync(
      utf8.encode(jsonEncode(input)),
      secretKey: key,
    );
    return base64.encode(box.concatenation());
  }
}

class _Decrypt extends Converter<String, Object?> {
  const _Decrypt(this.key);
  final SecretKeyData key;

  @override
  Object? convert(String input) {
    final box = SecretBox.fromConcatenation(
      base64.decode(input),
      nonceLength: _nonceLength,
      macLength: _macLength,
    );
    return jsonDecode(utf8.decode(_cipher.decryptSync(box, secretKey: key)));
  }
}

/// Where the database key lives. On Android it is the Keystore-backed
/// [SecureLedgerKeyStore]; tests use an in-memory fake.
abstract class LedgerKeyStore {
  /// The saved key, or null when none has been saved yet. Throws when the
  /// platform store cannot be read, which is not the same as "no key".
  Future<List<int>?> read();
  Future<void> write(List<int> key);
}

List<int> newLedgerKey() {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(32, (_) => random.nextInt(256)));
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

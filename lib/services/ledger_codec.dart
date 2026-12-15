import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:sembast/utils/sembast_import_export.dart';

// No Flutter imports here: the browser storage test runs without Flutter.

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

Uint8List randomBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

List<int> newLedgerKey() => randomBytes(32);

/// A 256-bit key from a password with PBKDF2-HMAC-SHA256. Browsers derive it
/// with Web Crypto. Takes a record so it can be passed to `compute`.
Future<List<int>> derivePasswordKey((String, List<int>, int) args) async {
  final (password, salt, iterations) = args;
  final key = await Pbkdf2.hmacSha256(
    iterations: iterations,
    bits: 256,
  ).deriveKeyFromPassword(password: password, nonce: salt);
  return key.extractBytes();
}

/// Copies the unencrypted database [from] to [to], encrypted with [codec],
/// then reopens the copy and throws unless it matches the original.
Future<void> copyLedgerEncrypted(
  DatabaseFactory factory, {
  required String from,
  required String to,
  required SembastCodec codec,
}) async {
  final source = await factory.openDatabase(from);
  final Map<String, Object?> original;
  try {
    original = await exportDatabase(source);
  } finally {
    await source.close();
  }
  final copy = await importDatabase(original, factory, to, codec: codec);
  await copy.close();
  final check = await factory.openDatabase(to, codec: codec);
  try {
    if (jsonEncode(await exportDatabase(check)) != jsonEncode(original)) {
      throw StateError('Encrypted copy does not match');
    }
  } finally {
    await check.close();
  }
}

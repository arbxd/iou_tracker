import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

class WrongPassword implements Exception {
  const WrongPassword();
  @override
  String toString() => 'Wrong password, or the file is damaged.';
}

/// Password-protected backup files: PBKDF2-HMAC-SHA256 derives an AES-256-GCM
/// key from the password. The file stays JSON so it is easy to recognise.
class BackupCrypto {
  static const format = 'iou-tracker-encrypted';
  static const defaultIterations = 300000;

  static bool isEncrypted(String raw) {
    try {
      final data = jsonDecode(raw.replaceFirst('﻿', '').trim());
      return data is Map && data['format'] == format;
    } on FormatException {
      return false;
    }
  }

  static Future<String> encrypt(
    String plain,
    String password, {
    int iterations = defaultIterations,
  }) async {
    final salt = SecretKeyData.random(length: 16).bytes;
    final key = await _key(password, salt, iterations);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(plain),
      secretKey: SecretKey(key),
    );
    return jsonEncode({
      'format': format,
      'version': 1,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': iterations,
      'salt': base64Encode(salt),
      'cipher': 'AES-256-GCM',
      'nonce': base64Encode(box.nonce),
      'data': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  static Future<String> decrypt(String raw, String password) async {
    final Map data;
    final List<int> salt, nonce, cipherText, mac;
    final int iterations;
    try {
      data = jsonDecode(raw.replaceFirst('﻿', '').trim()) as Map;
      if (data['format'] != format ||
          data['version'] != 1 ||
          data['kdf'] != 'PBKDF2-HMAC-SHA256' ||
          data['cipher'] != 'AES-256-GCM') {
        throw const FormatException();
      }
      iterations = data['iterations'] as int;
      salt = base64Decode(data['salt'] as String);
      nonce = base64Decode(data['nonce'] as String);
      cipherText = base64Decode(data['data'] as String);
      mac = base64Decode(data['mac'] as String);
    } catch (_) {
      throw const FormatException('This protected backup is damaged.');
    }
    if (salt.length != 16 ||
        nonce.length != 12 ||
        mac.length != 16 ||
        iterations < 1 ||
        iterations > 10000000) {
      throw const FormatException('This protected backup is damaged.');
    }
    final key = await _key(password, salt, iterations);
    try {
      final plain = await AesGcm.with256bits().decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: SecretKey(key),
      );
      return utf8.decode(plain);
    } on SecretBoxAuthenticationError {
      throw const WrongPassword();
    }
  }

  // On Android this runs in a background isolate so the UI stays responsive;
  // browsers derive the key with Web Crypto.
  static Future<List<int>> _key(
    String password,
    List<int> salt,
    int iterations,
  ) => compute(_derive, (password, salt, iterations));

  static Future<List<int>> _derive((String, List<int>, int) args) async {
    final (password, salt, iterations) = args;
    final key = await Pbkdf2.hmacSha256(
      iterations: iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: salt);
    return key.extractBytes();
  }
}

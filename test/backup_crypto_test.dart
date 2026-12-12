import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/services/backup_crypto.dart';

void main() {
  const plain = '{"version":2,"map_people":{"p":{"name":"Asha ₹"}}}';

  test('a protected backup opens only with its password', () async {
    final locked = await BackupCrypto.encrypt(
      plain,
      'correct horse',
      iterations: 1000,
    );
    expect(BackupCrypto.isEncrypted(locked), isTrue);
    expect(BackupCrypto.isEncrypted(plain), isFalse);
    expect(BackupCrypto.isEncrypted('not json'), isFalse);
    expect(locked, isNot(contains('Asha')));
    expect(await BackupCrypto.decrypt(locked, 'correct horse'), plain);
    await expectLater(
      BackupCrypto.decrypt(locked, 'wrong'),
      throwsA(isA<WrongPassword>()),
    );
  });

  test('each export uses a fresh salt and nonce', () async {
    final a = jsonDecode(
      await BackupCrypto.encrypt(plain, 'pw', iterations: 1000),
    );
    final b = jsonDecode(
      await BackupCrypto.encrypt(plain, 'pw', iterations: 1000),
    );
    expect(a['salt'], isNot(b['salt']));
    expect(a['nonce'], isNot(b['nonce']));
    expect(a['data'], isNot(b['data']));
  });

  test('tampered or damaged files are refused', () async {
    final data = jsonDecode(
      await BackupCrypto.encrypt(plain, 'pw', iterations: 1000),
    ) as Map;
    final bytes = base64Decode(data['data'] as String)..[0] ^= 1;
    final tampered = jsonEncode({...data, 'data': base64Encode(bytes)});
    await expectLater(
      BackupCrypto.decrypt(tampered, 'pw'),
      throwsA(isA<WrongPassword>()),
    );
    await expectLater(
      BackupCrypto.decrypt(jsonEncode({...data, 'salt': null}), 'pw'),
      throwsFormatException,
    );
  });

  test('the default strength is what new exports use', () async {
    final data = jsonDecode(await BackupCrypto.encrypt(plain, 'pw')) as Map;
    expect(data['iterations'], BackupCrypto.defaultIterations);
    expect(await BackupCrypto.decrypt(jsonEncode(data), 'pw'), plain);
  });
}

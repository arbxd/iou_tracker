import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sembast/sembast_io.dart';
import 'package:sembast/utils/sembast_import_export.dart';

import 'ledger_encryption.dart';

const plainLedgerFile = 'iou-ledgers.db';
const encryptedLedgerFile = 'iou-ledgers.enc.db';

/// Opens the on-device ledger encrypted with a key from [keys], moving an
/// older unencrypted ledger across first.
///
/// The move is all-or-nothing: the encrypted copy is written to a temporary
/// file, reopened and compared with the original before it replaces it. If
/// any step fails the temporary file is removed and the unencrypted ledger is
/// opened as before, so no data is lost and the move is retried next launch.
Future<Database> openEncryptedLedger(
  String directory,
  LedgerKeyStore keys, {
  DatabaseFactory? factory,
  DateTime Function() now = DateTime.now,
}) async {
  final dbFactory = factory ?? databaseFactoryIo;
  final plain = path.join(directory, plainLedgerFile);
  final encrypted = path.join(directory, encryptedLedgerFile);
  final temporary = '$encrypted.tmp';

  List<int>? key;
  Object? keyError;
  try {
    key = await keys.read();
  } catch (error) {
    keyError = error;
  }

  if (File(encrypted).existsSync()) {
    // A key that can't be read right now may work next time: never set the
    // ledger aside for that.
    if (keyError != null) throw keyError;
    if (key != null) {
      try {
        final db = await dbFactory.openDatabase(
          encrypted,
          codec: ledgerCodec(key),
        );
        // A previous move that stopped just before removing the old file.
        if (File(plain).existsSync()) await _deleteFile(plain);
        return db;
      } on DatabaseException catch (error) {
        if (error.code != DatabaseException.errInvalidCodec) rethrow;
      }
    }
    await File(encrypted)
        .rename('$encrypted.unreadable-${now().millisecondsSinceEpoch}');
    unreadableLedgerSetAside.value = true;
  }

  // The key store is unavailable: keep working unencrypted for now.
  if (keyError != null) return dbFactory.openDatabase(plain);

  if (key == null) {
    final created = newLedgerKey();
    var persisted = false;
    try {
      await keys.write(created);
      persisted = listEquals(await keys.read(), created);
    } catch (_) {}
    // Never encrypt with a key that might not be there next launch.
    if (!persisted) return dbFactory.openDatabase(plain);
    key = created;
  }
  final codec = ledgerCodec(key);

  if (!File(plain).existsSync()) {
    return dbFactory.openDatabase(encrypted, codec: codec);
  }

  if (!await _moveToEncrypted(dbFactory, plain, temporary, encrypted, codec)) {
    return dbFactory.openDatabase(plain);
  }
  await _deleteFile(plain);
  return dbFactory.openDatabase(encrypted, codec: codec);
}

Future<bool> _moveToEncrypted(
  DatabaseFactory factory,
  String plain,
  String temporary,
  String encrypted,
  SembastCodec codec,
) async {
  try {
    if (File(temporary).existsSync()) await File(temporary).delete();
    final source = await factory.openDatabase(plain);
    final Map<String, Object?> original;
    try {
      original = await exportDatabase(source);
    } finally {
      await source.close();
    }
    final copy = await importDatabase(
      original,
      factory,
      temporary,
      codec: codec,
    );
    await copy.close();
    final check = await factory.openDatabase(temporary, codec: codec);
    try {
      if (jsonEncode(await exportDatabase(check)) != jsonEncode(original)) {
        throw StateError('Encrypted copy does not match');
      }
    } finally {
      await check.close();
    }
    await File(temporary).rename(encrypted);
    return true;
  } catch (_) {
    try {
      if (File(temporary).existsSync()) await File(temporary).delete();
    } catch (_) {}
    return false;
  }
}

Future<void> _deleteFile(String file) async {
  try {
    await File(file).delete();
  } catch (_) {
    // Harmless: the encrypted file wins on every later launch, and the next
    // launch tries again.
  }
}

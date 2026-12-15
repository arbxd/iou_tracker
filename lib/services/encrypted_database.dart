import 'dart:io';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sembast/sembast_io.dart';

import 'ledger_encryption.dart';

const plainLedgerFile = 'iou-ledgers.db';
const encryptedLedgerFile = 'iou-ledgers.enc.db';
const ledgerLockFile = 'iou-ledgers.lock';

/// Opens the on-device ledger encrypted with a key from [keys], moving an
/// older unencrypted ledger across first.
///
/// The move is all-or-nothing: the encrypted copy is written to a temporary
/// file, reopened and compared with the original before it replaces it. If
/// any step fails the temporary file is removed and the unencrypted ledger is
/// opened as before, so no data is lost and the move is retried next launch.
///
/// All of it happens under a lock file, so two copies of the app starting
/// together cannot both create a key or both move the ledger.
Future<Database> openEncryptedLedger(
  String directory,
  LedgerKeyStore keys, {
  DatabaseFactory? factory,
  DateTime Function() now = DateTime.now,
}) => withLockFile(
  File(path.join(directory, ledgerLockFile)),
  () => _open(directory, keys, factory ?? databaseFactoryIo, now),
);

Future<Database> _open(
  String directory,
  LedgerKeyStore keys,
  DatabaseFactory dbFactory,
  DateTime Function() now,
) async {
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
    await copyLedgerEncrypted(
      factory,
      from: plain,
      to: temporary,
      codec: codec,
    );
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
    // Harmless: an encrypted ledger wins over an old plain one on every later
    // launch, which tries again, and a lock left behind goes stale.
  }
}

/// Runs [action] while holding [lock], a file only one caller can create at a
/// time. Others wait for it to be deleted. The holder keeps its modified time
/// fresh, so one left behind by a crash is recognised after [staleAfter] and
/// removed.
Future<T> withLockFile<T>(
  File lock,
  Future<T> Function() action, {
  Duration staleAfter = const Duration(seconds: 15),
}) async {
  var failures = 0;
  while (true) {
    try {
      await lock.create(exclusive: true);
      break;
    } on FileSystemException {
      final stat = await lock.stat();
      if (stat.type == FileSystemEntityType.notFound) {
        // Just released, or the folder cannot be written to at all.
        if (++failures > 20) rethrow;
      } else if (DateTime.now().difference(stat.modified).abs() > staleAfter) {
        await _deleteFile(lock.path);
        continue;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  final alive = Timer.periodic(staleAfter ~/ 5, (_) {
    lock.setLastModified(DateTime.now()).ignore();
  });
  try {
    return await action();
  } finally {
    alive.cancel();
    await _deleteFile(lock.path);
  }
}

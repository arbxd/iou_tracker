import 'dart:async';
import 'dart:convert';

import 'package:sembast/sembast.dart';

import 'ledger_codec.dart';

// No Flutter imports here: the browser storage test runs without Flutter.

class WrongPassphrase implements Exception {
  const WrongPassphrase();
  @override
  String toString() => 'That passphrase is not right. Try again.';
}

class VaultAlreadySetUp implements Exception {
  const VaultAlreadySetUp();
  @override
  String toString() =>
      'A passphrase was already set in another tab. Enter that one to open '
      'your ledger.';
}

/// Keeps the vault's details, none of them secret: localStorage in the
/// browser, memory in tests.
abstract class VaultRecordStore {
  String? read();

  /// Saves [value], or removes it when null.
  void write(String? value);
}

/// The web ledger, encrypted like the Android one but with a key made from a
/// passphrase, because a browser has no Keystore to hold a random key. The
/// passphrase and the key are never saved: only the salt, the iteration
/// count and a value encrypted with the key, to recognise the passphrase.
class LedgerVault {
  LedgerVault(this._factory, this._record, {this.iterations = 600000});

  /// PBKDF2 rounds for a new passphrase; an existing one keeps its own.
  final int iterations;
  final DatabaseFactory _factory;
  final VaultRecordStore _record;

  static const minLength = 8;

  /// Where versions without encryption kept the ledger.
  static const plainName = 'iou-ledgers';
  static const _check = 'iou-ledger';

  final _opened = Completer<Database>();
  List<int>? _key;

  /// Completes once the owner has set or entered the passphrase.
  Future<Database> get database => _opened.future;
  bool get isOpen => _opened.isCompleted;

  /// Whether a passphrase has been chosen in this browser.
  bool get isSetUp => _record.read() != null;

  /// Sets the passphrase, moving an older unencrypted ledger across first.
  ///
  /// The move is all-or-nothing: the encrypted copy has its own name and is
  /// compared with the original before the saved details point to it. Until
  /// then the original is untouched and a failed attempt can be repeated.
  Future<void> create(String passphrase) async {
    if (passphrase.length < minLength) {
      throw ArgumentError('Use at least $minLength characters.');
    }
    if (isSetUp) throw const VaultAlreadySetUp();
    final salt = randomBytes(16);
    final key = await derivePasswordKey((passphrase, salt, iterations));
    final codec = ledgerCodec(key);
    // A name of its own, so an unfinished earlier attempt is never reused.
    final name = '$plainName-enc-${base64Url.encode(randomBytes(9))}';
    Database? db;
    try {
      if (await _factory.databaseExists(plainName)) {
        await copyLedgerEncrypted(
          _factory,
          from: plainName,
          to: name,
          codec: codec,
        );
      }
      db = await _factory.openDatabase(name, codec: codec);
      if (isSetUp) throw const VaultAlreadySetUp();
      _record.write(
        jsonEncode({
          'version': 1,
          'database': name,
          'kdf': 'PBKDF2-HMAC-SHA256',
          'iterations': iterations,
          'salt': base64Encode(salt),
          'check': codec.codec!.encode(_check),
        }),
      );
    } catch (_) {
      await db?.close();
      _delete(name);
      rethrow;
    }
    _finish(db, key);
  }

  /// Opens the ledger, or throws [WrongPassphrase].
  Future<void> unlock(String passphrase) async {
    if (isOpen) return;
    final details = _details();
    final key = await _keyFor(passphrase, details);
    if (key == null) throw const WrongPassphrase();
    final db = await _factory.openDatabase(
      details['database'] as String,
      codec: ledgerCodec(key),
    );
    _finish(db, key);
  }

  /// Whether [passphrase] is the one that opened the ledger.
  Future<bool> verify(String passphrase) async =>
      isOpen && await _keyFor(passphrase, _details()) != null;

  /// Deletes the encrypted ledger and its passphrase from this browser, for
  /// an owner who has forgotten it. Only before it is opened.
  Future<void> erase() async {
    if (isOpen) throw StateError('The ledger is open.');
    final name = _details()['database'] as String;
    _record.write(null);
    _delete(name);
  }

  Map<String, dynamic> _details() {
    final raw = _record.read();
    if (raw == null) throw StateError('No passphrase has been set.');
    final details = jsonDecode(raw) as Map<String, dynamic>;
    if (details['version'] != 1) {
      throw StateError('This ledger needs a newer version of the app.');
    }
    return details;
  }

  Future<List<int>?> _keyFor(
    String passphrase,
    Map<String, dynamic> details,
  ) async {
    final open = _key;
    final key = await derivePasswordKey((
      passphrase,
      base64Decode(details['salt'] as String),
      details['iterations'] as int,
    ));
    if (open != null) return _same(open, key) ? key : null;
    try {
      final check = ledgerCodec(key).codec!.decode(details['check'] as String);
      return check == _check ? key : null;
    } catch (_) {
      return null; // The wrong key fails the cipher's tag check.
    }
  }

  static bool _same(List<int> a, List<int> b) {
    var difference = a.length ^ b.length;
    for (var i = 0; i < a.length && i < b.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  void _finish(Database db, List<int> key) {
    _key = key;
    _opened.complete(db);
    // Moved, or left by a move that stopped just before this.
    _delete(plainName);
  }

  /// Best effort and not waited for: a browser holds a delete back while
  /// another tab has the database open.
  void _delete(String name) =>
      unawaited(_factory.deleteDatabase(name).then((_) {}, onError: (_) {}));
}

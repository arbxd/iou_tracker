import 'package:sembast/sembast.dart';
import 'package:uuid/uuid.dart';

import '../models/ledger.dart';
import 'ledger_store.dart';
import 'local_db_io.dart' if (dart.library.js_interop) 'local_db_web.dart';

export 'local_db_io.dart'
    if (dart.library.js_interop) 'local_db_web.dart'
    show ledgerVault;

class LocalLedgerStore implements LedgerStore {
  LocalLedgerStore(this.owner, {Future<Database>? database})
    : _injected = database;
  @override
  final String owner;
  final Future<Database>? _injected;
  // A metadata-only save (backup completed or account changed) also invalidates
  // a stale tab, even if the ledger content version has stayed the same.
  String? _lastWrite;
  static Future<Database>? _deviceDatabase;
  Future<Database> get _db => _injected ?? (_deviceDatabase ??= _open());

  static Future<Database> _open() async {
    try {
      return await openLedgerDatabase();
    } catch (_) {
      _deviceDatabase = null;
      rethrow;
    }
  }

  RecordRef<String, Map<String, Object?>> get _record =>
      stringMapStoreFactory.store('google').record(owner);

  @override
  Future<LedgerSnapshot> read() async {
    final row = await _record.get(await _db);
    _lastWrite = row?['write_id'] as String?;
    if (row == null) return LedgerSnapshot(Ledger(), 'empty');
    return LedgerSnapshot(
      Ledger.fromJson(Map<String, dynamic>.from(row['book'] as Map), owner),
      row['version'] as String,
      backedUpVersion: row['backup'] as String?,
    );
  }

  @override
  Future<void> save(String expected, LedgerSnapshot next) async {
    final writeId = const Uuid().v4();
    await (await _db).transaction((txn) async {
      final previous = await _record.get(txn);
      if ((previous?['version'] ?? 'empty') != expected ||
          previous?['write_id'] != _lastWrite) {
        throw LedgerChanged();
      }
      await _record.put(txn, {
        'write_id': writeId,
        'version': next.version,
        'book': next.book.toJson(),
        'backup': next.backedUpVersion,
      });
    });
    _lastWrite = writeId;
  }
}

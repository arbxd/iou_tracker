import 'package:sembast/sembast.dart';
import 'package:uuid/uuid.dart';

import '../models/ledger.dart';
import 'ledger_store.dart';
import 'local_db_io.dart' if (dart.library.js_interop) 'local_db_web.dart';

export 'local_db_io.dart'
    if (dart.library.js_interop) 'local_db_web.dart'
    show ledgerVault;

/// The owner of every device's ledger before devices had an ID of their own.
/// IDs start with it.
const legacyDeviceOwner = 'device';

class LocalLedgerStore implements LedgerStore {
  LocalLedgerStore(this.owner, {Future<Database>? database, this.adopt = false})
    : _injected = database;
  @override
  final String owner;

  /// Whether to take over this device's ledger when it is saved under an
  /// earlier ID: the one all devices shared up to 1.0.9, or one the
  /// secret store has lost since.
  final bool adopt;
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

  static final _store = stringMapStoreFactory.store('google');
  RecordRef<String, Map<String, Object?>> get _record => _store.record(owner);

  /// Moves the ledger saved under an earlier ID to [owner], in one step.
  Future<Map<String, Object?>?> _adopt() async =>
      (await _db).transaction((txn) async {
        final own = await _record.get(txn);
        if (own != null) return own;
        final earlier = (await _store.findKeys(txn)).where(
          (key) =>
              key == legacyDeviceOwner || key.startsWith('$legacyDeviceOwner-'),
        );
        if (earlier.isEmpty) return null;
        final from = _store.record(earlier.first);
        final row = (await from.get(txn))!;
        final book = Ledger.fromJson(
          Map<String, dynamic>.from(row['book'] as Map),
          owner,
          adopt: true,
        );
        final moved = {...row, 'book': book.toJson()};
        await _record.put(txn, moved);
        await from.delete(txn);
        return moved;
      });

  @override
  Future<LedgerSnapshot> read() async {
    var row = await _record.get(await _db);
    if (row == null && adopt) row = await _adopt();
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

import '../models/ledger.dart';

class LedgerSnapshot {
  const LedgerSnapshot(this.book, this.version, {this.backedUpVersion});
  final Ledger book;
  final String version;
  final String? backedUpVersion;
}

class LedgerChanged implements Exception {
  @override
  String toString() =>
      'The ledger changed on another device or tab. Reopen this action to review the updated values.';
}

abstract class LedgerStore {
  String get owner;
  Future<LedgerSnapshot> read();
  Future<void> save(String expected, LedgerSnapshot next);
}

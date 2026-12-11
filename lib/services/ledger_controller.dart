import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:synchronized/synchronized.dart';
import 'package:uuid/uuid.dart';
import '../models/expense_split.dart';
import '../models/ledger.dart';
import '../models/person.dart';
import 'drive_backup.dart';
import 'ledger_store.dart';

class LedgerController extends ChangeNotifier {
  LedgerController(this.store, {this.drive});
  final LedgerStore store;
  final DriveBackup? drive;
  final _lock = Lock();
  final _driveLock = Lock();
  static const uuid = Uuid();
  LedgerSnapshot? snapshot;
  String? loadError;
  String? backupMessage;
  Timer? _backupTimer;
  bool _closed = false;
  String get owner => store.owner;
  Ledger get book => snapshot!.book;

  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> refresh() => _lock.synchronized(() async {
        try {
          snapshot = await store.read();
          loadError = null;
          if (snapshot!.version != 'empty' &&
              snapshot!.version != snapshot!.backedUpVersion) {
            _scheduleBackup();
          }
        } catch (e) {
          loadError = e.toString();
        }
        _notify();
      });

  Future<void> _save(String expected, LedgerSnapshot next) async {
    if (_closed) throw StateError('Account signed out.');
    try {
      await store.save(expected, next);
      snapshot = next;
    } on LedgerChanged {
      snapshot = await store.read();
      rethrow;
    } finally {
      _notify();
    }
  }

  Future<T> change<T>(T Function(Ledger book) edit, {String? expected}) =>
      _lock.synchronized(() async {
        final current = snapshot!;
        if (expected != null && current.version != expected) {
          throw LedgerChanged();
        }
        final next = current.book.copy();
        final result = edit(next);
        next.validate(owner);
        await _save(
            current.version,
            LedgerSnapshot(next, uuid.v4(),
                backedUpVersion: current.backedUpVersion));
        _scheduleBackup();
        return result;
      });

  void _scheduleBackup() {
    if (drive == null || _closed) return;
    _backupTimer?.cancel();
    _backupTimer = Timer(const Duration(seconds: 3), () async {
      try {
        await backUp();
      } catch (e) {
        backupMessage = e.toString();
        _notify();
      }
    });
  }

  Future<Person> addPerson(
          {required String name,
          String? phone,
          required int avatarColorIndex,
          String? expected}) =>
      change((book) {
        final p = Person(
            id: uuid.v4(),
            userId: owner,
            name: name.trim(),
            phone: phone,
            avatarColorIndex: avatarColorIndex,
            createdAt: DateTime.now());
        book.people[p.id] = p;
        return p;
      }, expected: expected);

  Future<void> splitExpense(String description, ExpenseSplit split) =>
      change((book) {
        split.validate();
        final group = uuid.v4();
        final now = DateTime.now();
        for (final share in split.sharesInPaise.entries) {
          final id = uuid.v4();
          book.entries[id] = LedgerEntry(
              id: id,
              personId: share.key,
              kind: EntryKind.lent,
              amountPaise: share.value,
              note: 'Split: $description',
              splitGroupId: group,
              date: now);
        }
      });

  /// Only an explicit user choice can supersede branches not in our baseline.
  Future<void> backUp({Set<String>? reviewedHeads}) =>
      _driveLock.synchronized(() async {
        if (_closed) return;
        final current = snapshot!;
        final heads = DriveRevision.heads(await drive!.list());
        final versions = heads.map((h) => h.version).toSet();
        final alreadyUploaded =
            versions.length == 1 && versions.contains(current.version);
        if (!alreadyUploaded) {
          final baseline = current.backedUpVersion;
          final expected = reviewedHeads ?? {if (baseline != null) baseline};
          if (expected.length != versions.length ||
              !expected.containsAll(versions)) {
            throw DriveConflict(heads);
          }
        }
        // A resolution can restore older contents, but must create a new child
        // version instead of making an ancestor its own descendant.
        final version = !alreadyUploaded &&
                (reviewedHeads != null || current.version == 'empty')
            ? uuid.v4()
            : current.version;
        if (!alreadyUploaded) {
          await drive!.upload(current.book, version, versions);
        }
        await _lock.synchronized(() async {
          final latest = snapshot!;
          // Edits made while offline or while the upload ran are still pending;
          // only advance the backup baseline, never replace their contents.
          final localVersion =
              latest.version == current.version ? version : latest.version;
          await _save(
              latest.version,
              LedgerSnapshot(latest.book, localVersion,
                  backedUpVersion: version));
          backupMessage = null;
          _notify();
        });
      });

  Future<void> restore(DriveRevision revision, String expected) =>
      _driveLock.synchronized(() async {
        if (snapshot!.version != expected) throw LedgerChanged();
        final restored = await drive!.download(revision);
        await _lock.synchronized(() async {
          if (snapshot!.version != expected) throw LedgerChanged();
          _backupTimer?.cancel();
          backupMessage = null;
          await _save(
              expected,
              LedgerSnapshot(restored, revision.version,
                  backedUpVersion: revision.version));
        });
      });

  @override
  void dispose() {
    _closed = true;
    _backupTimer?.cancel();
    drive?.close();
    super.dispose();
  }
}

class LedgerScope extends InheritedNotifier<LedgerController> {
  const LedgerScope(
      {super.key, required LedgerController controller, required super.child})
      : super(notifier: controller);
  static LedgerController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LedgerScope>()!.notifier!;
  static LedgerController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LedgerScope>()!.notifier!;
}

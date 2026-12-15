import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synchronized/synchronized.dart';
import 'package:uuid/uuid.dart';

import '../models/expense_split.dart';
import '../models/ledger.dart';
import '../models/person.dart';
import 'drive_backup.dart';
import 'ledger_store.dart';

class LedgerController extends ChangeNotifier {
  LedgerController(this.store, {this._drive});
  final LedgerStore store;
  DriveBackup? _drive;

  /// Present while a Google account is connected for backups.
  DriveBackup? get drive => _drive;
  final _lock = Lock();
  final _driveLock = Lock();
  static const uuid = Uuid();
  LedgerSnapshot? snapshot;
  String? loadError;
  String? backupMessage;

  /// Automatic backups are paused until the user taps to resume them.
  bool backupNeedsTap = false;

  /// When the last backup to the connected account succeeded, if known.
  DateTime? lastBackupAt;
  // Keeps the name it had before devices had their own ID.
  static const _lastBackupKey = 'last_backup_at_device';

  /// Best effort: a missing time only hides the line in Settings.
  Future<void> _rememberBackupTime(DateTime? at) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      at == null
          ? await prefs.remove(_lastBackupKey)
          : await prefs.setString(_lastBackupKey, at.toIso8601String());
    } catch (_) {}
  }

  bool _backupTimeRequested = false;

  /// Loads the saved time once, without holding up the ledger.
  void _loadBackupTime() {
    if (_backupTimeRequested) return;
    _backupTimeRequested = true;
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final saved = DateTime.tryParse(prefs.getString(_lastBackupKey) ?? '');
        if (saved != null && lastBackupAt == null) {
          lastBackupAt = saved;
          _notify();
        }
      } catch (_) {}
    }());
  }

  Timer? _backupTimer;

  /// Backups that failed in a row. Each one doubles the wait before the next
  /// automatic attempt, up to 32 times the usual three seconds.
  int _backupFailures = 0;
  Duration get _backupDelay =>
      const Duration(seconds: 3) * (1 << min(_backupFailures, 5));
  bool _closed = false;
  String get owner => store.owner;
  Ledger get book => snapshot!.book;

  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> refresh() => _lock.synchronized(() async {
    _loadBackupTime();
    try {
      snapshot = await store.read();
      loadError = null;
      if (hasUnbackedChanges) _scheduleBackup();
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

  /// Applies [edit] and saves. [typed] is false for data that was accepted
  /// before, such as a backup file, which may be over today's length limits.
  Future<T> change<T>(
    T Function(Ledger book) edit, {
    String? expected,
    bool typed = true,
  }) => _lock.synchronized(() async {
    final current = snapshot!;
    if (expected != null && current.version != expected) {
      throw LedgerChanged();
    }
    final next = current.book.copy();
    final result = edit(next);
    next.validate(owner);
    if (typed) next.checkTextLimits(current.book);
    await _save(
      current.version,
      LedgerSnapshot(next, uuid.v4(), backedUpVersion: current.backedUpVersion),
    );
    _scheduleBackup();
    return result;
  });

  bool get hasUnbackedChanges {
    final s = snapshot;
    return s != null && s.version != 'empty' && s.version != s.backedUpVersion;
  }

  /// Connects or disconnects Google Drive without touching the device data.
  /// A different Google account than last time has its own backup history,
  /// so the baseline is cleared and its backups are reviewed before upload.
  Future<void> connectDrive(DriveBackup? next, {bool newAccount = false}) =>
      _driveLock.synchronized(() async {
        _backupTimer?.cancel();
        _drive?.close();
        _drive = null;
        backupMessage = null;
        backupNeedsTap = false;
        _backupFailures = 0;
        if (newAccount) {
          lastBackupAt = null;
          unawaited(_rememberBackupTime(null));
          await _lock.synchronized(() async {
            final s = snapshot;
            if (s != null && s.backedUpVersion != null) {
              await _save(s.version, LedgerSnapshot(s.book, s.version));
            }
          });
        }
        _drive = next;
        _notify();
        if (hasUnbackedChanges) _scheduleBackup();
      });

  void _scheduleBackup() {
    if (_drive == null || _closed || backupNeedsTap) return;
    _backupTimer?.cancel();
    _backupTimer = Timer(_backupDelay, () async {
      // Read now, not when the timer was set: the owner may have signed out
      // or switched accounts since.
      final drive = _drive;
      if (drive == null || _closed || !hasUnbackedChanges) return;
      try {
        await backUp(expectedDrive: drive);
      } on DriveNeedsTap {
        // Waits for the owner, as does a conflict. backUp has reported both.
      } on DriveConflict {
        // See above.
      } catch (_) {
        _scheduleBackup();
      }
    });
  }

  Future<Person> addPerson({
    required String name,
    String? phone,
    required int avatarColorIndex,
    String? expected,
  }) => change((book) {
    final p = Person(
      id: uuid.v4(),
      userId: owner,
      name: name.trim(),
      phone: phone,
      avatarColorIndex: avatarColorIndex,
      createdAt: DateTime.now(),
    );
    book.people[p.id] = p;
    return p;
  }, expected: expected);

  static const splitNotePrefix = 'Split: ';

  Future<void> splitExpense(String description, ExpenseSplit split) =>
      change((book) {
        split.validate();
        final group = uuid.v4();
        final now = DateTime.now();
        for (final share in split.owedShares.entries) {
          final id = uuid.v4();
          book.entries[id] = LedgerEntry(
            id: id,
            personId: share.key,
            kind: EntryKind.lent,
            amountPaise: share.value,
            note: '$splitNotePrefix$description',
            splitGroupId: group,
            date: now,
          );
        }
      });

  /// Puts back what a delete removed, for Undo. Anything whose ID has been
  /// reused since, or whose person is gone, stays as it is now. Returns how
  /// many transactions came back.
  Future<int> undoDelete({
    Person? person,
    required List<LedgerEntry> entries,
  }) => change((book) {
    if (person != null) book.people.putIfAbsent(person.id, () => person);
    var restored = 0;
    for (final e in entries) {
      if (book.people.containsKey(e.personId) &&
          !book.entries.containsKey(e.id)) {
        book.entries[e.id] = e;
        restored++;
      }
    }
    // Never save a ledger that an undo has left inconsistent.
    book.validate(owner);
    return restored;
  }, typed: false);

  /// Only an explicit user choice can supersede branches not in our baseline.
  Future<void> backUp({
    Set<String>? reviewedHeads,
    DriveBackup? expectedDrive,
  }) => _driveLock.synchronized(() async {
    final drive = _drive;
    if (expectedDrive != null && !identical(expectedDrive, drive)) {
      throw StateError('Google account changed. Review the backups again.');
    }
    if (_closed || drive == null) return;
    try {
      final current = snapshot!;
      final heads = DriveRevision.heads(await drive.list());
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
      final version =
          !alreadyUploaded &&
              (reviewedHeads != null || current.version == 'empty')
          ? uuid.v4()
          : current.version;
      if (!alreadyUploaded) {
        await drive.upload(current.book, version, versions);
      }
      await _lock.synchronized(() async {
        final latest = snapshot!;
        // Edits made while offline or while the upload ran are still pending;
        // only advance the backup baseline, never replace their contents.
        final localVersion = latest.version == current.version
            ? version
            : latest.version;
        await _save(
          latest.version,
          LedgerSnapshot(latest.book, localVersion, backedUpVersion: version),
        );
        backupMessage = null;
        backupNeedsTap = false;
        _backupFailures = 0;
        lastBackupAt = DateTime.now();
        unawaited(_rememberBackupTime(lastBackupAt));
        _notify();
      });
    } catch (e) {
      _backupFailures++;
      backupMessage = e.toString();
      backupNeedsTap = e is DriveNeedsTap;
      _notify();
      rethrow;
    }
  });

  /// Asks Google for access (call from a tap), then backs up.
  Future<void> resumeBackup({Set<String>? reviewedHeads}) async {
    final drive = _drive;
    if (drive == null) throw StateError('Connect Google first.');
    await drive.headers(true);
    await backUp(reviewedHeads: reviewedHeads, expectedDrive: drive);
  }

  bool get isEmpty =>
      snapshot == null ||
      (snapshot!.book.people.isEmpty && snapshot!.book.entries.isEmpty);

  Future<void> restore(
    DriveRevision revision,
    String expected, {
    DriveBackup? expectedDrive,
  }) => _driveLock.synchronized(() async {
    final drive = _drive;
    if (drive == null || (expectedDrive != null && drive != expectedDrive)) {
      throw StateError('Google account changed. Review the backups again.');
    }
    if (snapshot!.version != expected) throw LedgerChanged();
    final restored = await drive.download(revision, owner);
    await _lock.synchronized(() async {
      if (snapshot!.version != expected) throw LedgerChanged();
      _backupTimer?.cancel();
      await _save(
        expected,
        LedgerSnapshot(
          restored,
          revision.version,
          backedUpVersion: revision.version,
        ),
      );
      backupNeedsTap = false;
      backupMessage = null;
      _notify();
    });
  });

  @override
  void dispose() {
    _closed = true;
    _backupTimer?.cancel();
    _drive?.close();
    super.dispose();
  }
}

class LedgerScope extends InheritedNotifier<LedgerController> {
  const LedgerScope({
    super.key,
    required LedgerController controller,
    required super.child,
  }) : super(notifier: controller);
  static LedgerController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LedgerScope>()!.notifier!;
  static LedgerController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LedgerScope>()!.notifier!;
}

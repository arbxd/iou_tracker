import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../services/accounts.dart';
import '../../services/drive_backup.dart';
import '../../services/ledger_controller.dart';

class DriveSettingsScreen extends StatefulWidget {
  const DriveSettingsScreen({super.key});
  @override
  State<DriveSettingsScreen> createState() => _DriveSettingsScreenState();
}

class _DriveSettingsScreenState extends State<DriveSettingsScreen> {
  bool _busy = false;
  DriveBackup? _listedDrive;
  String? _message;
  List<DriveRevision> _revisions = [];
  Set<String>? _conflictingHeads;

  Future<void> _run(Future<void> Function(LedgerController) action) async {
    if (_busy) return;
    final ledger = LedgerScope.read(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action(ledger);
    } on GoogleSignInException catch (e) {
      if (mounted) {
        setState(
          () => _message = e.code == GoogleSignInExceptionCode.canceled
              ? 'Google Drive access was not granted. Tap Back up now and choose Allow.'
              : 'Google Drive access failed: ${e.description ?? e.code.name}',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _list(LedgerController ledger) async {
    final drive = ledger.drive!;
    final all = await drive.list();
    if (!mounted || drive != ledger.drive) return;
    final heads = DriveRevision.heads(all).map((r) => r.version).toSet();
    final base = ledger.snapshot!.backedUpVersion;
    setState(() {
      _listedDrive = drive;
      _revisions = all;
      _conflictingHeads =
          (heads.length > 1 ||
              (heads.isNotEmpty && !heads.contains(base)) ||
              (heads.isEmpty && base != null))
          ? heads
          : null;
      if (all.isEmpty) _message = 'No backup in this Google account yet.';
    });
  }

  Future<bool> _confirm(String title, String message, String button) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(button),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _backup(LedgerController ledger) async {
    final drive = ledger.drive!;
    final heads = drive == _listedDrive ? _conflictingHeads : null;
    if (heads != null &&
        !await _confirm(
          'Use this device’s copy?',
          'Other Drive backups differ. Make this device’s ledger the current backup? Previous copies will still be available.',
          'Use this copy',
        )) {
      return;
    }
    await drive.headers(true);
    try {
      await ledger.backUp(reviewedHeads: heads, expectedDrive: drive);
    } on DriveConflict {
      await _list(ledger);
      rethrow;
    }
    await _list(ledger);
    if (mounted) {
      setState(
        () => _message = ledger.hasUnbackedChanges
            ? 'Snapshot backed up. Newer edits are pending.'
            : 'Backed up to your private Google Drive folder.',
      );
    }
  }

  Future<void> _restore(LedgerController ledger, DriveRevision revision) async {
    final drive = _listedDrive!;
    final snapshot = ledger.snapshot!;
    final dirty =
        snapshot.version != 'empty' &&
        snapshot.version != snapshot.backedUpVersion;
    if (!await _confirm(
      'Restore this backup?',
      'Replace this device’s ${snapshot.book.people.length} people and ${snapshot.book.entries.length} transactions with ${revision.people} people and ${revision.entries} transactions?'
          '${dirty ? '\n\nThis device has changes that are not backed up.' : ''}',
      'Restore',
    )) {
      return;
    }
    await drive.headers(true);
    await ledger.restore(revision, snapshot.version, expectedDrive: drive);
    await _list(ledger);
    if (mounted) {
      setState(
        () =>
            _message = _conflictingHeads == null ? 'Restored to this device.' : 'Restored to this device. Choose “Use this device’s copy” to also make it the current Drive backup.',
      );
    }
  }

  Future<void> _cleanup(LedgerController ledger) async {
    final drive = ledger.drive!;
    await drive.headers(true);
    final all = await drive.list();
    final candidates = DriveRevision.cleanupCandidates(all, DateTime.now());
    if (!mounted || drive != ledger.drive) return;
    if (candidates.isEmpty) {
      setState(() => _message = 'No older backups can be safely removed.');
      return;
    }
    final date = DateFormat('d MMM yyyy');
    if (!await _confirm(
      'Delete older Drive backups?',
      'Permanently delete the oldest ${candidates.length} of ${all.length} backups for ${drive.email}, dated ${date.format(candidates.first.createdAt)} through ${date.format(candidates.last.createdAt)}? The latest 20, daily copies for 30 days, monthly copies for 12 months and their connecting history are kept.',
      'Delete older backups',
    )) {
      return;
    }
    if (drive != ledger.drive) throw StateError('Google account changed.');
    try {
      await drive.cleanup(candidates);
    } finally {
      if (drive == ledger.drive) await _list(ledger);
    }
    if (mounted) {
      setState(() => _message = 'Removed ${candidates.length} older backups.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    final saved = ledger.snapshot!.backedUpVersion == ledger.snapshot!.version;
    if (ledger.drive == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Google Drive')),
        body: const Padding(
          padding: EdgeInsets.all(20),
          child: Text('Google is not connected. Connect it in Settings.'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Google Drive')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            accounts.google?.email ?? '',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            saved
                ? 'This device’s ledger is backed up.'
                : 'Your ledger is saved on this device.',
          ),
          Text(
            ledger.backupNeedsTap
                ? 'Google wants you to confirm access again before the next '
                      'backup. Tap Back up now to continue.'
                : 'Backs up automatically after each change, to a private '
                      'folder in your Drive that only IOU Tracker can open. '
                      'On another device, sign in and restore a backup below.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: _busy ? null : () => _run(_backup),
                child: Text(
                  _conflictingHeads == null
                      ? 'Back up now'
                      : 'Use this device’s copy',
                ),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run((l) async {
                        await l.drive!.headers(true);
                        await _list(l);
                      }),
                child: const Text('Find backups'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _run(_cleanup),
                child: const Text('Review backup cleanup'),
              ),
            ],
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_message != null || ledger.backupMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_message ?? ledger.backupMessage!),
            ),
          if (_conflictingHeads != null)
            const Text(
              'The Drive history differs from this device. Restore a backup below, or keep this device’s copy.',
            ),
          if (_listedDrive == ledger.drive)
            for (final revision in _revisions)
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(
                  DateFormat('d MMM yyyy').format(revision.createdAt),
                ),
                subtitle: Text(
                  '${DateFormat('h:mm:ss a').format(revision.createdAt)} · '
                  '${revision.people} people · ${revision.entries} transactions',
                ),
                trailing: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run((l) => _restore(l, revision)),
                  child: const Text('Restore'),
                ),
              ),
        ],
      ),
    );
  }
}

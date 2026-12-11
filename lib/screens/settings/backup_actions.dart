import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../services/accounts.dart';
import '../../services/backup_crypto.dart';
import '../../services/drive_backup.dart';
import '../../services/ledger_file.dart';
import 'drive_settings_screen.dart';

/// Backup flows shared by Settings and the empty Dashboard.
class BackupActions {
  static bool _busy = false;

  static Future<void> _guard(BuildContext context,
      Future<void> Function(void Function(String) say) action) async {
    if (_busy) return;
    _busy = true;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger.showSnackBar(SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
    try {
      await action(say);
    } on GoogleSignInException catch (e) {
      say(e.code == GoogleSignInExceptionCode.canceled
          ? 'Google backup was not turned on.'
          : 'Google sign-in failed: ${e.description ?? e.code.name}');
    } on ImportFormatException catch (e) {
      say(e.message);
    } catch (e) {
      say('$e');
    } finally {
      _busy = false;
    }
  }

  /// One tap: sign in, allow Drive, then back up or offer to restore.
  static Future<void> turnOnGoogle(BuildContext context) =>
      _guard(context, (say) async {
        final user = await accounts.connectGoogle();
        final ledger = accounts.ledger;
        final all = await ledger.drive!.list();
        final heads = DriveRevision.heads(all)
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (heads.isEmpty) {
          if (!ledger.isEmpty) await ledger.backUp();
          say('Google Drive backup is on for ${user.email}.');
          return;
        }
        final newest = heads.first;
        final baseline = ledger.snapshot!.backedUpVersion;
        if (heads.length == 1 && newest.version == baseline) {
          await ledger.backUp();
          say('Google Drive backup is on for ${user.email}.');
          return;
        }
        if (!context.mounted) return;
        final choice = await showDialog<_DriveChoice>(
            context: context,
            builder: (_) => _FoundBackupDialog(
                newest: newest, deviceEmpty: ledger.isEmpty));
        if (choice == _DriveChoice.restore) {
          await ledger.restore(newest, ledger.snapshot!.version);
          if (heads.length == 1) {
            say('Restored your backup. Backup is on.');
          } else {
            await ledger.backUp(
                reviewedHeads: heads.map((h) => h.version).toSet());
            say('Restored the newest backup. Backup is on.');
          }
        } else if (choice == _DriveChoice.keepDevice) {
          await ledger.backUp(
              reviewedHeads: heads.map((h) => h.version).toSet());
          say('Backed up this device. Earlier Drive backups are still available in Settings.');
        } else {
          say('Backup is paused until you choose. Open Settings → Google Drive.');
        }
      });

  /// After a reload on the web, or when Google asks again.
  static Future<void> resumeGoogle(BuildContext context) =>
      _guard(context, (say) async {
        try {
          await accounts.ledger.resumeBackup();
          say('Backed up to Google Drive.');
        } on DriveConflict {
          if (!context.mounted) return;
          await Navigator.push(context,
              MaterialPageRoute(builder: (_) => const DriveSettingsScreen()));
        }
      });

  static Future<void> export(BuildContext context) =>
      _guard(context, (say) async {
        final book = accounts.ledger.book;
        if (book.people.isEmpty) {
          say('Nothing to export yet.');
          return;
        }
        final password = await showDialog<String>(
            context: context, builder: (_) => const _ExportPasswordDialog());
        if (password == null) return;
        var text = LedgerFile.export(book);
        if (password.isNotEmpty) {
          text = await BackupCrypto.encrypt(text, password);
        }
        final saved = await FilePicker.saveFile(
            fileName: LedgerFile.fileName(DateTime.now()),
            bytes: utf8.encode(text),
            mimeType: 'text/plain');
        if (saved != null || kIsWeb) {
          say('Exported ${_plural(book.people.length, 'person', 'people')} and ${_plural(book.entries.length, 'transaction')}'
              '${password.isEmpty ? '' : ', protected with your password'}.');
        }
      });

  static Future<void> import(BuildContext context) =>
      _guard(context, (say) async {
        final picked = await FilePicker.pickFile(
            type: FileType.custom, allowedExtensions: const ['txt', 'json']);
        if (picked == null) return;
        var text =
            utf8.decode(await picked.readAsBytes(), allowMalformed: true);
        if (BackupCrypto.isEncrypted(text)) {
          if (!context.mounted) return;
          final decrypted = await showDialog<String>(
              context: context, builder: (_) => _UnlockDialog(encrypted: text));
          if (decrypted == null) return;
          text = decrypted;
        }
        final plan = LedgerFile.parse(text);
        if (plan.people.isEmpty) {
          say('No people found in this file.');
          return;
        }
        if (!context.mounted) return;
        final confirmed = await showDialog<bool>(
            context: context, builder: (_) => _ImportPreviewDialog(plan: plan));
        if (confirmed != true) return;
        final ledger = accounts.ledger;
        final before = ledger.book.people.length;
        final added =
            await ledger.change((book) => plan.apply(book, ledger.owner));
        final people = ledger.book.people.length - before;
        say(added == 0 && people == 0
            ? 'Nothing new to import.'
            : 'Imported ${_plural(added, 'transaction')} and ${_plural(people, 'new person', 'new people')}.');
      });
}

enum _DriveChoice { restore, keepDevice }

class _FoundBackupDialog extends StatelessWidget {
  const _FoundBackupDialog({required this.newest, required this.deviceEmpty});
  final DriveRevision newest;
  final bool deviceEmpty;

  @override
  Widget build(BuildContext context) {
    final when = DateFormat('d MMM yyyy, h:mm a').format(newest.createdAt);
    final summary = '${_plural(newest.people, 'person', 'people')} and '
        '${_plural(newest.entries, 'transaction')}, saved $when';
    return AlertDialog(
      title: const Text('Found a backup in your Drive'),
      content: Text(deviceEmpty
          ? 'Restore it to this device?\n\n$summary.'
          : 'Your Drive has a different backup ($summary).\n\n'
              'Replace this device\'s data with it, or keep this device\'s data '
              'and make it the latest backup? Either way, nothing is deleted from Drive.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Decide later')),
        if (!deviceEmpty)
          TextButton(
              onPressed: () => Navigator.pop(context, _DriveChoice.keepDevice),
              child: const Text('Keep this device')),
        FilledButton(
            onPressed: () => Navigator.pop(context, _DriveChoice.restore),
            child: Text(deviceEmpty ? 'Restore' : 'Use Drive backup')),
      ],
    );
  }
}

class _ImportPreviewDialog extends StatelessWidget {
  final ImportPlan plan;
  const _ImportPreviewDialog({required this.plan});

  String _rupees(int paise) {
    final v = (paise.abs() / 100);
    final text =
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    return '${paise > 0 ? '+' : paise < 0 ? '-' : ''}₹$text';
  }

  @override
  Widget build(BuildContext context) {
    final skipped = plan.skippedCurrencies.entries
        .map((e) => '${e.value} in ${e.key}')
        .join(', ');
    return AlertDialog(
      title: const Text('Import backup?'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_plural(plan.people.length, 'person', 'people')}, '
              '${_plural(plan.entryCount, 'transaction')}. Balances in this backup:',
              style: GoogleFonts.inter(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in plan.people)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(p.name,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(fontSize: 14)),
                          ),
                          Text(
                            p.netPaise == 0 ? 'Settled' : _rupees(p.netPaise),
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: p.netPaise > 0
                                  ? AppTheme.owedGreen
                                  : p.netPaise < 0
                                      ? AppTheme.oweRed
                                      : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (skipped.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Skipped (not in ₹): $skipped.',
                style: GoogleFonts.inter(fontSize: 12, color: AppTheme.oweRed),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Nothing is replaced. People with the same name are merged, '
              'and transactions already here are skipped, so importing '
              'the same file again adds nothing.',
              style: GoogleFonts.inter(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Import'),
        ),
      ],
    );
  }
}

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

class _ExportPasswordDialog extends StatefulWidget {
  const _ExportPasswordDialog();
  @override
  State<_ExportPasswordDialog> createState() => _ExportPasswordDialogState();
}

class _ExportPasswordDialogState extends State<_ExportPasswordDialog> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _protect = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_protect) return Navigator.pop(context, '');
    if (_password.text.length < 6) {
      return setState(() => _error = 'Use at least 6 characters.');
    }
    if (_password.text != _confirm.text) {
      return setState(() => _error = 'The passwords do not match.');
    }
    Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Export backup'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Protect with a password'),
              subtitle: Text(_protect
                  ? 'You will need this password to restore. It cannot be recovered.'
                  : 'Without a password, anyone with the file can read it.'),
              value: _protect,
              onChanged: (v) => setState(() {
                _protect = v;
                _error = null;
              }),
            ),
            if (_protect) ...[
              TextField(
                controller: _password,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _confirm,
                obscureText: true,
                onSubmitted: (_) => _submit(),
                decoration:
                    const InputDecoration(labelText: 'Confirm password'),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: const TextStyle(color: AppTheme.oweRed)),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Export')),
        ],
      );
}

class _UnlockDialog extends StatefulWidget {
  const _UnlockDialog({required this.encrypted});
  final String encrypted;
  @override
  State<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends State<_UnlockDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final text = await BackupCrypto.decrypt(widget.encrypted, _password.text);
      if (mounted) Navigator.pop(context, text);
    } on WrongPassword catch (e) {
      if (mounted) setState(() => _error = '$e');
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Password-protected backup'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _password,
            obscureText: true,
            autofocus: true,
            enabled: !_busy,
            onSubmitted: (_) => _unlock(),
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          if (_busy)
            const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator()),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child:
                  Text(_error!, style: const TextStyle(color: AppTheme.oweRed)),
            ),
        ]),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: _busy ? null : _unlock, child: const Text('Unlock')),
        ],
      );
}

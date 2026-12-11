import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../services/supabase_service.dart';
import '../../services/accounts.dart';
import '../../services/ledger_controller.dart';
import 'drive_settings_screen.dart';
import 'copy_account_screen.dart';
import '../../services/theme_controller.dart';
import '../../services/who_owes_me_import.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isLoggingOut = false;
  bool _isImporting = false;

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  Future<void> _importWhoOwesMe() async {
    if (_isImporting) return;
    setState(() => _isImporting = true);
    try {
      final picked = await FilePicker.pickFile(
          type: FileType.custom, allowedExtensions: const ['txt', 'json']);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final plan =
          WhoOwesMeImporter.parse(utf8.decode(bytes, allowMalformed: true));
      if (plan.people.isEmpty) {
        _showMessage('No people found in this backup.');
        return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
          context: context, builder: (_) => _ImportPreviewDialog(plan: plan));
      if (confirmed != true || !mounted) return;
      final ledger = LedgerScope.read(context);
      final before = ledger.book.people.length;
      final added =
          await ledger.change((book) => plan.apply(book, ledger.owner));
      final people = ledger.book.people.length - before;
      _showMessage(added == 0 && people == 0
          ? 'Nothing new to import.'
          : 'Imported ${_plural(added, 'transaction')} and ${_plural(people, 'new person', 'new people')}.');
    } on ImportFormatException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      _showMessage('Import failed: $e');
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _signOut() async {
    final ledger = LedgerScope.read(context);
    final pending = ledger.drive != null &&
        ledger.snapshot!.version != 'empty' &&
        ledger.snapshot!.version != ledger.snapshot!.backedUpVersion;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out'),
        content: Text(pending
            ? 'You have changes saved only on this device. Sign in with the same Google account to access them again.'
            : 'Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.oweRed),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isLoggingOut = true);
    try {
      await accounts.signOut();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error signing out: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = accounts.email;

    try {
      await accounts.resetPassword();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Password reset email sent to $email'),
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    final google = ledger.drive != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Account card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.primary,
                  AppTheme.primary.withValues(alpha: 0.8),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.person_rounded,
                          color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Account',
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            accounts.email,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    google
                        ? 'Google account · private ledger'
                        : 'Email account · Supabase',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section: Appearance
          _sectionHeader('Appearance'),
          const SizedBox(height: 12),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemeController.mode,
            builder: (context, mode, _) => SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto_rounded),
                    label: Text('System'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_rounded),
                    label: Text('Light'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_rounded),
                    label: Text('Dark'),
                  ),
                ],
                selected: {mode},
                showSelectedIcon: false,
                onSelectionChanged: (s) => ThemeController.set(s.first),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Section: Account
          _sectionHeader('Account'),
          const SizedBox(height: 8),
          if (!google)
            _settingsTile(
              icon: Icons.lock_outline_rounded,
              title: 'Reset Password',
              subtitle: 'Send a password reset email',
              onTap: _resetPassword,
            ),
          if (google)
            _settingsTile(
                icon: Icons.cloud_outlined,
                title: 'Google Drive',
                subtitle: ledger.backupMessage ??
                    (ledger.snapshot!.backedUpVersion ==
                            ledger.snapshot!.version
                        ? 'Backed up · restore or manage copies'
                        : 'Saved on this device · back up or restore'),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const DriveSettingsScreen()))),
          const SizedBox(height: 24),

          // Section: Data
          _sectionHeader('Data'),
          const SizedBox(height: 8),
          if (google && SupabaseService.configured)
            _settingsTile(
                icon: Icons.move_to_inbox_outlined,
                title: 'Copy existing email account',
                subtitle:
                    'Preview balances and copy them into this Google account',
                onTap: () async {
                  final copied = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const CopyAccountScreen()));
                  if (copied == true) {
                    _showMessage('Copied and verified your balances.');
                  }
                }),
          _settingsTile(
            icon: Icons.file_download_outlined,
            title: 'Import from Who Owes Me',
            subtitle: 'People and transactions from a backup file',
            onTap: _isImporting ? null : _importWhoOwesMe,
            trailing: _isImporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
          ),
          const SizedBox(height: 24),

          // Section: About
          _sectionHeader('About'),
          const SizedBox(height: 8),
          _settingsTile(
            icon: Icons.info_outline_rounded,
            title: 'IOU Tracker',
            subtitle: 'Version 1.0.2',
          ),
          const SizedBox(height: 24),

          // Sign out
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _isLoggingOut ? null : _signOut,
              icon: _isLoggingOut
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_rounded),
              label: Text(_isLoggingOut ? 'Signing out...' : 'Sign Out'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.oweRed,
                side: const BorderSide(color: AppTheme.oweRed, width: 1.2),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.grey,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppTheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: AppTheme.primary, size: 20),
        ),
        title: Text(
          title,
          style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w500),
        ),
        subtitle: subtitle != null
            ? Text(subtitle,
                style: GoogleFonts.inter(fontSize: 12, color: Colors.grey))
            : null,
        trailing: trailing ??
            (onTap != null
                ? const Icon(Icons.chevron_right_rounded,
                    color: Colors.grey, size: 22)
                : null),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: onTap,
      ),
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
              'People with the same name are merged. Entries already '
              'imported are skipped, so it is safe to run this again.',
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

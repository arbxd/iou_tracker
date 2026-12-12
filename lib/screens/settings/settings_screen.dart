import 'package:material_ui/material_ui.dart';
import '../../config/theme.dart';
import '../../services/accounts.dart';
import '../../services/ledger_controller.dart';
import '../../services/theme_controller.dart';
import 'backup_actions.dart';
import 'drive_settings_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _turnOff(BuildContext context, LedgerController ledger) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Turn off Google backup?'),
        content: Text(
            'Your data stays on this device and your Drive backups are kept. '
            'Changes stop backing up until you turn it on again.'
            '${ledger.hasUnbackedChanges ? '\n\nRecent changes are not backed up yet.' : ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.oweRed),
            child: const Text('Turn off'),
          ),
        ],
      ),
    );
    if (confirmed == true) await accounts.disconnectGoogle();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    return ListenableBuilder(
        listenable: accounts, builder: (context, _) => _build(context, ledger));
  }

  Widget _build(BuildContext context, LedgerController ledger) {
    final google = accounts.google;
    final status = google == null
        ? 'Saved on this device'
        : ledger.backupNeedsTap
            ? 'Backups paused · tap Resume below'
            : ledger.backupMessage != null
                ? 'Backup needs attention'
                : ledger.hasUnbackedChanges
                    ? 'Changes awaiting backup'
                    : ledger.snapshot?.backedUpVersion != null
                        ? 'Backed up to Google Drive'
                        : 'No backup yet';
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Status card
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
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                      google != null
                          ? Icons.cloud_done_outlined
                          : Icons.phone_android_rounded,
                      color: Colors.white,
                      size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        google?.email ?? 'No account needed',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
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

          // Section: Backup
          _sectionHeader('Backup'),
          const SizedBox(height: 8),
          if (google != null) ...[
            if (ledger.backupNeedsTap)
              _settingsTile(
                icon: Icons.cloud_sync_outlined,
                title: 'Resume Google Drive backup',
                subtitle: 'Google needs you to confirm once more',
                onTap: () => BackupActions.resumeGoogle(context),
              ),
            _settingsTile(
                icon: Icons.cloud_outlined,
                title: 'Google Drive',
                subtitle: ledger.backupNeedsTap
                    ? 'Restore or manage backups'
                    : ledger.backupMessage ??
                        'Automatic · restore or manage backups',
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const DriveSettingsScreen()))),
            _settingsTile(
              icon: Icons.cloud_off_outlined,
              title: 'Turn off Google backup',
              subtitle: 'Keep using the data on this device',
              onTap: () => _turnOff(context, ledger),
            ),
          ] else if (Accounts.supportsGoogle)
            _settingsTile(
              icon: Icons.cloud_upload_outlined,
              title: 'Back up to Google Drive',
              subtitle: 'Automatic, after every change. Restore on any device',
              onTap: () => BackupActions.turnOnGoogle(context),
            ),
          _settingsTile(
            icon: Icons.file_upload_outlined,
            title: 'Export backup file',
            subtitle: 'Save a .txt file, optionally with a password',
            onTap: () => BackupActions.export(context),
          ),
          _settingsTile(
            icon: Icons.file_download_outlined,
            title: 'Import backup file',
            subtitle: 'An IOU Tracker or Who Owes Me backup',
            onTap: () => BackupActions.import(context),
          ),
          const SizedBox(height: 24),

          // Section: About
          _sectionHeader('About'),
          const SizedBox(height: 8),
          _settingsTile(
            icon: Icons.info_outline_rounded,
            title: 'IOU Tracker',
            subtitle: 'Version 1.0.7',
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
        style: const TextStyle(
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
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
        subtitle: subtitle != null
            ? Text(subtitle,
                style: const TextStyle(fontSize: 12, color: Colors.grey))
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

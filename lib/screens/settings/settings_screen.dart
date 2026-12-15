import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_info.dart';
import '../../config/theme.dart';
import '../../services/accounts.dart';
import '../../services/app_lock.dart';
import '../../services/due_reminders.dart';
import '../../services/ledger_controller.dart';
import '../../services/privacy_controller.dart';
import '../../services/theme_controller.dart';
import '../../widgets/debt_tile.dart';
import '../../widgets/ui_kit.dart';
import '../people/statement_actions.dart';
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
          '${ledger.hasUnbackedChanges ? '\n\nRecent changes are not backed up yet.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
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
      listenable: accounts,
      builder: (context, _) => _build(context, ledger),
    );
  }

  Widget _build(BuildContext context, LedgerController ledger) {
    final google = accounts.google;
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final last = ledger.lastBackupAt;
    final lastText = last == null ? null : 'Last backup ${_relative(last)}';

    // Status: what is true right now, in one line, and what to do about it.
    final (
      IconData icon,
      Color tint,
      String title,
      String detail,
    ) = google == null
        ? (
            Icons.phone_android_rounded,
            scheme.primary,
            'Saved on this device only',
            'Back up to Google Drive or export a file so you can '
                'restore if this device is lost.',
          )
        : ledger.backupNeedsTap
        ? (
            Icons.cloud_off_outlined,
            colors.warning,
            'Backups paused',
            'Google needs you to confirm access. Tap Resume below.',
          )
        : ledger.backupMessage != null
        ? (
            Icons.sync_problem_outlined,
            scheme.error,
            'Backup failed',
            '${ledger.backupMessage}'
                '${lastText == null ? '' : '\n$lastText'}',
          )
        : ledger.hasUnbackedChanges
        ? (
            Icons.cloud_upload_outlined,
            scheme.primary,
            'Changes waiting to back up',
            'They back up automatically when you are online.'
                '${lastText == null ? '' : '\n$lastText'}',
          )
        : ledger.snapshot?.backedUpVersion != null
        ? (
            Icons.cloud_done_outlined,
            colors.positive,
            'Backed up to Google Drive',
            lastText ?? 'Everything is backed up.',
          )
        : (
            Icons.cloud_queue_outlined,
            scheme.primary,
            'No backup yet',
            'The first backup runs after your next change.',
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageList(
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(Ui.radiusSmall),
                      ),
                      child: Icon(icon, color: tint, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          if (google != null)
                            Text(
                              google.email,
                              style: TextStyle(
                                fontSize: 13,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            detail,
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SectionHeader('Backup & restore'),
          TileGroup(
            children: [
              if (google != null) ...[
                if (ledger.backupNeedsTap)
                  _tile(
                    context,
                    icon: Icons.cloud_sync_outlined,
                    title: 'Resume Google Drive backup',
                    subtitle: 'Google needs you to confirm once more',
                    onTap: () => BackupActions.resumeGoogle(context),
                  ),
                _tile(
                  context,
                  icon: Icons.cloud_outlined,
                  title: 'Google Drive backups',
                  subtitle: 'Restore an earlier backup or clean up old ones',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DriveSettingsScreen(),
                    ),
                  ),
                ),
                _tile(
                  context,
                  icon: Icons.cloud_off_outlined,
                  title: 'Turn off Google backup',
                  subtitle: 'Keep using the data on this device',
                  onTap: () => _turnOff(context, ledger),
                ),
              ] else if (Accounts.supportsGoogle)
                _tile(
                  context,
                  icon: Icons.cloud_upload_outlined,
                  title: 'Back up to Google Drive',
                  subtitle:
                      'Automatic after every change. Restore on any device',
                  onTap: () => BackupActions.turnOnGoogle(context),
                ),
              _tile(
                context,
                icon: Icons.file_upload_outlined,
                title: 'Export backup file',
                subtitle: 'Save a .txt file, optionally with a password',
                onTap: () => BackupActions.export(context),
              ),
              _tile(
                context,
                icon: Icons.file_download_outlined,
                title: 'Import backup file',
                subtitle: 'Preview changes before anything is saved',
                onTap: () => BackupActions.import(context),
              ),
              _tile(
                context,
                icon: Icons.table_view_outlined,
                title: 'Export statement (CSV)',
                subtitle: 'Every transaction, for a spreadsheet. Not a backup',
                onTap: () => exportStatement(context, ledger.book),
              ),
            ],
          ),
          if (google != null || Accounts.supportsGoogle)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'Google Drive keeps backup copies; it does not sync live '
                'between devices. To move to a new device, restore there.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          const SectionHeader('Appearance'),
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
          if (AppLock.supported) ...[
            const SectionHeader('Privacy'),
            TileGroup(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: AppLock.enabled,
                  builder: (context, on, _) => SwitchListTile(
                    secondary: Icon(Icons.lock_outline, color: scheme.primary),
                    title: const Text('App lock'),
                    subtitle: Text(
                      AppLock.usesPassphrase
                          ? 'Ask for your passphrase again after '
                                '${AppLock.sessionTimeout.inMinutes} minutes '
                                'without activity'
                          : 'Ask for your fingerprint, face or phone screen '
                                'lock to open the app',
                    ),
                    value: on,
                    onChanged: (value) async {
                      String? problem;
                      if (value) {
                        problem = await AppLock.enable();
                      } else {
                        await AppLock.disable();
                      }
                      if (problem != null && context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(problem)));
                      }
                    },
                  ),
                ),
                if (PrivacyController.supported)
                  ValueListenableBuilder<bool>(
                    valueListenable: PrivacyController.hideInRecents,
                    builder: (context, hide, _) => SwitchListTile(
                      secondary: Icon(
                        Icons.visibility_off_outlined,
                        color: scheme.primary,
                      ),
                      title: const Text('Hide in recent apps'),
                      subtitle: const Text(
                        'Blank the app in the app switcher. Also blocks '
                        'screenshots',
                      ),
                      value: hide,
                      onChanged: (value) async {
                        try {
                          await PrivacyController.set(value);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Could not change it: $e'),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
              ],
            ),
          ],
          if (DueReminders.supported) ...[
            const SectionHeader('Reminders'),
            TileGroup(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: DueReminders.enabled,
                  builder: (context, on, _) => SwitchListTile(
                    secondary: Icon(
                      Icons.notifications_outlined,
                      color: scheme.primary,
                    ),
                    title: const Text('Due-date reminders'),
                    subtitle: const Text(
                      'A notification at 9 am on the day money you lent is '
                      'due',
                    ),
                    value: on,
                    onChanged: (value) async {
                      String? problem;
                      if (value) {
                        problem = await DueReminders.enable(ledger.book);
                      } else {
                        await DueReminders.disable();
                      }
                      if (problem != null && context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(problem)));
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
          const SectionHeader('About'),
          TileGroup(
            children: [
              _tile(
                context,
                icon: Icons.info_outline_rounded,
                title: 'IOU Tracker',
                subtitle: 'Version $appVersion',
              ),
              _tile(
                context,
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy policy',
                subtitle: 'No ads or tracking. Copy the link to read it',
                onTap: () => _copy(context, privacyPolicyUrl),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _relative(DateTime at) {
    final now = DateTime.now();
    final diff = now.difference(at);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    if (sameDay) return 'today at ${DateFormat('h:mm a').format(at)}';
    return 'on ${DateFormat('d MMM yyyy, h:mm a').format(at)}';
  }

  static Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Link copied')));
    }
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    VoidCallback? onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      minTileHeight: 60,
      leading: Icon(icon, color: scheme.primary),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
      ),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: onTap == null
          ? null
          : Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
      onTap: onTap,
    );
  }
}

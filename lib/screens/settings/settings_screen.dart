import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../services/accounts.dart';
import '../../services/ledger_controller.dart';
import '../../services/theme_controller.dart';
import '../../widgets/google_connect.dart';
import 'drive_settings_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _disconnecting = false;

  Future<void> _disconnect() async {
    final ledger = LedgerScope.read(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disconnect Google?'),
        content: Text(
            'Your ledger stays on this device and your Drive backups are kept. '
            'Automatic backups stop until you connect again.'
            '${ledger.hasUnbackedChanges ? '\n\nRecent changes are not backed up yet.' : ''}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.oweRed),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _disconnecting = true);
    try {
      await accounts.disconnectGoogle();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not disconnect: $e')));
      }
    } finally {
      if (mounted) setState(() => _disconnecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    return ListenableBuilder(
        listenable: accounts, builder: (context, _) => _build(context, ledger));
  }

  Widget _build(BuildContext context, LedgerController ledger) {
    final google = accounts.google;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Storage card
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
                        google != null
                            ? 'Backed up with Google'
                            : 'Saved on this device',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        google?.email ??
                            'No account · data stays on this device',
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
          _sectionHeader('Backup & sync'),
          const SizedBox(height: 8),
          if (google != null) ...[
            _settingsTile(
                icon: Icons.cloud_outlined,
                title: 'Google Drive',
                subtitle: ledger.backupMessage ??
                    (ledger.hasUnbackedChanges
                        ? 'Saved on this device · back up or restore'
                        : 'Backed up · restore or manage copies'),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const DriveSettingsScreen()))),
            _settingsTile(
              icon: Icons.link_off_rounded,
              title: 'Disconnect Google',
              subtitle: 'Keep using the data on this device',
              onTap: _disconnecting ? null : _disconnect,
            ),
          ] else if (Accounts.supportsGoogle)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    accounts.wantsGoogle
                        ? 'Sign in again to resume Google Drive backups.'
                        : 'Connect Google to back up to a private folder in your Drive and restore on another device.',
                    style: GoogleFonts.inter(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  Center(child: GoogleConnect(accounts: accounts)),
                ],
              ),
            )
          else
            _settingsTile(
              icon: Icons.cloud_off_outlined,
              title: 'Google Drive backup',
              subtitle: 'Not available in this build',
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

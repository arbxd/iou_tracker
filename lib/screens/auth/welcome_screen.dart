import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../services/accounts.dart';
import '../../widgets/google_connect.dart';

/// First launch: choose between device-only storage and Google Drive backup.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.accounts});
  final Accounts accounts;

  @override
  Widget build(BuildContext context) {
    final muted =
        Theme.of(context).textTheme.bodyMedium?.color?.withValues(alpha: 0.6);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.primary, AppTheme.primaryLight],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primary.withValues(alpha: 0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded,
                        size: 40, color: Colors.white),
                  ),
                  const SizedBox(height: 24),
                  Text('IOU Tracker',
                      style: GoogleFonts.inter(
                          fontSize: 28, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text('How would you like to keep your ledger?',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(fontSize: 16, color: muted)),
                  const SizedBox(height: 32),
                  _Option(
                    icon: Icons.phone_android_rounded,
                    title: 'On this device',
                    body: 'No account needed. Your data stays on this device.',
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                          onPressed: accounts.useOnThisDevice,
                          child: const Text('Start without an account')),
                    ),
                  ),
                  if (Accounts.supportsGoogle) ...[
                    const SizedBox(height: 16),
                    _Option(
                      icon: Icons.cloud_outlined,
                      title: 'With Google Drive backup',
                      body:
                          'Saved on this device and backed up to a private folder in your Google Drive. Restore it on another phone or browser.',
                      child: GoogleConnect(accounts: accounts),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                      'You can connect or disconnect Google later in Settings.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(fontSize: 13, color: muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option(
      {required this.icon,
      required this.title,
      required this.body,
      required this.child});
  final IconData icon;
  final String title, body;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: AppTheme.primary),
            const SizedBox(width: 10),
            Text(title,
                style: GoogleFonts.inter(
                    fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          Text(body,
              style: GoogleFonts.inter(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 14),
          Center(child: child),
        ]),
      );
}

import 'package:material_ui/material_ui.dart';

import 'config/theme.dart';
import 'services/accounts.dart';
import 'services/due_reminders.dart';
import 'services/ledger_controller.dart';
import 'services/local_ledger_store.dart';
import 'services/theme_controller.dart';
import 'screens/dashboard/home_shell.dart';
import 'widgets/app_lock_gate.dart';
import 'widgets/vault_gate.dart';

class IOUTrackerApp extends StatelessWidget {
  const IOUTrackerApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ThemeController.mode,
    // Above the navigator so pushed routes see the same ledger and updates.
    builder: (context, mode, _) => LedgerScope(
      controller: accounts.ledger,
      child: MaterialApp(
        title: 'IOU Tracker',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        builder: (context, child) =>
            _ReminderSync(child: AppLockGate(child: child!)),
        home: ledgerVault == null
            ? const _LedgerHome()
            : VaultGate(vault: ledgerVault!, child: const _LedgerHome()),
      ),
    ),
  );
}

class _LedgerHome extends StatelessWidget {
  const _LedgerHome();
  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    if (ledger.snapshot != null) return const HomeShell();
    return Scaffold(
      body: Center(
        child: ledger.loadError == null
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Could not open your ledger: ${ledger.loadError}'),
                    TextButton(
                      onPressed: ledger.refresh,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Keeps due-date reminders in step with the ledger while they are on.
class _ReminderSync extends StatefulWidget {
  const _ReminderSync({required this.child});
  final Widget child;

  @override
  State<_ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends State<_ReminderSync> {
  String? _synced;

  @override
  void initState() {
    super.initState();
    DueReminders.enabled.addListener(_enabledChanged);
  }

  @override
  void dispose() {
    DueReminders.enabled.removeListener(_enabledChanged);
    super.dispose();
  }

  void _enabledChanged() => _synced = null;

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    final version = ledger.snapshot?.version;
    if (DueReminders.enabled.value && version != null && version != _synced) {
      _synced = version;
      DueReminders.sync(ledger.book);
    }
    return widget.child;
  }
}

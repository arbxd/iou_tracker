import 'package:material_ui/material_ui.dart';
import 'config/theme.dart';
import 'services/accounts.dart';
import 'services/ledger_controller.dart';
import 'services/theme_controller.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dashboard/home_shell.dart';

class IOUTrackerApp extends StatelessWidget {
  const IOUTrackerApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([accounts, ThemeController.mode]),
      builder: (context, _) {
        final ledger = accounts.ledger;
        final app = MaterialApp(
            key: ObjectKey(ledger),
            title: 'IOU Tracker',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeController.mode.value,
            home: ledger == null
                ? LoginScreen(accounts: accounts)
                : const _LedgerHome());
        // Above the navigator so pushed routes see the same account and updates.
        return ledger == null
            ? app
            : LedgerScope(controller: ledger, child: app);
      });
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
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Could not open your ledger: ${ledger.loadError}'),
                      TextButton(
                          onPressed: ledger.refresh,
                          child: const Text('Try again')),
                      TextButton(
                          onPressed: accounts.signOut,
                          child: const Text('Sign out')),
                    ]))));
  }
}

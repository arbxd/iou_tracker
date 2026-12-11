import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../services/ledger_controller.dart';
import '../../widgets/balance_card.dart';
import '../../widgets/debt_tile.dart';
import '../debts/add_debt_screen.dart';
import '../debts/split_expense_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    final recent = ledger.book.history().take(20);
    final balances = ledger.book.balances.values;
    final owed = balances.where((v) => v > 0).fold(0, (sum, v) => sum + v);
    final owe = balances.where((v) => v < 0).fold(0, (sum, v) => sum - v);
    return Scaffold(
      appBar: AppBar(
        title: const Text('IOU Tracker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: ledger.refresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: ledger.refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 100),
          children: [
            const SizedBox(height: 8),
            BalanceCard(
              owedToYouPaise: owed,
              youOwePaise: owe,
            ),
            const SizedBox(height: 24),

            // Quick actions
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.add_rounded,
                      label: 'Add Debt',
                      color: AppTheme.primary,
                      onTap: () => _navigateToAddDebt(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.call_split_rounded,
                      label: 'Split',
                      color: AppTheme.accent,
                      onTap: () => _navigateToSplit(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Recent activity
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Recent Activity',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),

            if (ledger.loadError != null)
              Text('Refresh failed: ${ledger.loadError}'),
            if (recent.isEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 56,
                      color: Colors.grey.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No transactions yet',
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ledger.drive == null
                          ? 'Add a person and start tracking'
                          : 'Add a person, or restore a backup in Settings → Google Drive',
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: Colors.grey.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final entry in recent)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: DebtTile(
                    entry: entry,
                    personName: ledger.book.people[entry.personId]?.name,
                  ),
                ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _navigateToAddDebt(context),
        child: const Icon(Icons.add_rounded, size: 28),
      ),
    );
  }

  Future<void> _navigateToAddDebt(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddDebtScreen()),
    );
  }

  Future<void> _navigateToSplit(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SplitExpenseScreen()),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

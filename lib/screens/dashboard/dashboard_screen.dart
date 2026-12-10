import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../models/debt.dart';
import '../../services/supabase_service.dart';
import '../../widgets/balance_card.dart';
import '../../widgets/debt_tile.dart';
import '../../models/person.dart';
import '../debts/add_debt_screen.dart';
import '../debts/split_expense_screen.dart';
import '../debts/debt_detail_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, double> _stats = {'owed_to_you': 0, 'you_owe': 0, 'net': 0};
  List<Debt> _recentDebts = [];
  Map<String, Person> _peopleMap = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final stats = await SupabaseService.getDashboardStats();
      final debts = await SupabaseService.getDebts();
      final people = await SupabaseService.getPeople();

      final map = <String, Person>{};
      for (final p in people) {
        map[p.id] = p;
      }

      if (mounted) {
        setState(() {
          _stats = stats;
          _recentDebts = debts.take(20).toList();
          _peopleMap = map;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('IOU Tracker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => _isLoading = true);
              _loadData();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 100),
                children: [
                  const SizedBox(height: 8),
                  BalanceCard(
                    owedToYou: _stats['owed_to_you'] ?? 0,
                    youOwe: _stats['you_owe'] ?? 0,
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
                            onTap: () => _navigateToAddDebt(),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _QuickAction(
                            icon: Icons.call_split_rounded,
                            label: 'Split',
                            color: AppTheme.accent,
                            onTap: () => _navigateToSplit(),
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

                  if (_recentDebts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 40),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 56,
                            color: Colors.grey.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No debts yet',
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add a person and start tracking',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              color: Colors.grey.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...List.generate(_recentDebts.length, (i) {
                      final debt = _recentDebts[i];
                      final person = _peopleMap[debt.personId];
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 4),
                        child: DebtTile(
                          debt: debt,
                          personName: person?.name,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    DebtDetailScreen(debt: debt, person: person),
                              ),
                            );
                            _loadData();
                          },
                        ),
                      );
                    }),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _navigateToAddDebt,
        child: const Icon(Icons.add_rounded, size: 28),
      ),
    );
  }

  Future<void> _navigateToAddDebt() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddDebtScreen()),
    );
    _loadData();
  }

  Future<void> _navigateToSplit() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SplitExpenseScreen()),
    );
    _loadData();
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

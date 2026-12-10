import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../models/person.dart';
import '../../models/debt.dart';
import '../../services/supabase_service.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/debt_tile.dart';
import '../debts/add_debt_screen.dart';
import '../debts/debt_detail_screen.dart';
import 'dart:math';

class PersonDetailScreen extends StatefulWidget {
  final Person person;

  const PersonDetailScreen({super.key, required this.person});

  @override
  State<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _PersonDetailScreenState extends State<PersonDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Debt> _debts = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadDebts();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadDebts() async {
    try {
      final debts =
          await SupabaseService.getDebts(personId: widget.person.id);
      if (mounted) {
        setState(() {
          _debts = debts;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Debt> get _activeDebts =>
      _debts.where((d) => d.status != DebtStatus.paid).toList();
  List<Debt> get _paidDebts =>
      _debts.where((d) => d.status == DebtStatus.paid).toList();

  double get _netBalance {
    double balance = 0;
    for (final d in _activeDebts) {
      balance += d.type == DebtType.lent ? d.remaining : -d.remaining;
    }
    return balance;
  }

  @override
  Widget build(BuildContext context) {
    final balance = _netBalance;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.person.name),
        actions: [
          PopupMenuButton(
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, color: Colors.red, size: 20),
                    SizedBox(width: 8),
                    Text('Delete person',
                        style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
            onSelected: (value) async {
              if (value == 'delete') {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete person?'),
                    content: Text(
                        'This will delete ${widget.person.name} and all their debts.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: TextButton.styleFrom(
                            foregroundColor: Colors.red),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (confirm == true && mounted) {
                  await SupabaseService.deletePerson(widget.person.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Person header with balance
                Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: Colors.grey.withValues(alpha: 0.15)),
                  ),
                  child: Row(
                    children: [
                      PersonAvatar(
                        initials: widget.person.initials,
                        colorIndex: widget.person.avatarColorIndex,
                        size: 56,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.person.name,
                              style: GoogleFonts.inter(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (widget.person.phone != null)
                              Text(
                                widget.person.phone!,
                                style: GoogleFonts.inter(
                                  fontSize: 14,
                                  color: Colors.grey,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            balance == 0
                                ? 'Settled'
                                : '₹${balance.abs().toStringAsFixed(0)}',
                            style: GoogleFonts.inter(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: balance == 0
                                  ? Colors.grey
                                  : balance > 0
                                      ? AppTheme.owedGreen
                                      : AppTheme.oweRed,
                            ),
                          ),
                          if (balance != 0)
                            Text(
                              balance > 0 ? 'owes you' : 'you owe',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Balance chart
                if (_debts.isNotEmpty) _buildBalanceChart(),

                const SizedBox(height: 8),

                // Tabs
                TabBar(
                  controller: _tabController,
                  labelColor: AppTheme.primary,
                  unselectedLabelColor: Colors.grey,
                  indicatorColor: AppTheme.primary,
                  dividerColor: Theme.of(context).dividerTheme.color,
                  tabs: [
                    Tab(text: 'All (${_debts.length})'),
                    Tab(text: 'Active (${_activeDebts.length})'),
                    Tab(text: 'Paid (${_paidDebts.length})'),
                  ],
                ),

                // Tab content
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildDebtList(_debts),
                      _buildDebtList(_activeDebts),
                      _buildDebtList(_paidDebts),
                    ],
                  ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_debt_person',
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  AddDebtScreen(preselectedPerson: widget.person),
            ),
          );
          _loadDebts();
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Debt'),
      ),
    );
  }

  Widget _buildBalanceChart() {
    // Build running balance over time from debts sorted by date
    final sorted = List<Debt>.from(_debts)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    // Calculate cumulative balance at each debt entry
    List<double> balances = [];
    List<String> labels = [];
    double running = 0;
    String dateKey(DateTime dt) => '${dt.day}/${dt.month}';
    String timeOf(DateTime dt) =>
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    final dateCounts = <String, int>{};
    for (final d in sorted) {
      final k = dateKey(d.createdAt);
      dateCounts[k] = (dateCounts[k] ?? 0) + 1;
    }
    final allSameDay = dateCounts.length == 1;
    for (final d in sorted) {
      running += d.type == DebtType.lent ? d.amount : -d.amount;
      balances.add(running);
      final dt = d.createdAt;
      final date = dateKey(dt);
      if (allSameDay) {
        labels.add(timeOf(dt));
      } else if (dateCounts[date]! > 1) {
        labels.add('$date ${timeOf(dt)}');
      } else {
        labels.add(date);
      }
    }

    if (balances.isEmpty) return const SizedBox.shrink();

    final maxVal = balances.map((b) => b.abs()).reduce(max).clamp(1.0, double.infinity);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bar_chart_rounded, size: 16, color: Colors.grey[500]),
              const SizedBox(width: 6),
              Text(
                'Balance History',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[500],
                ),
              ),
              const Spacer(),
              Text(
                '₹${balances.last.toStringAsFixed(0)}',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: balances.last >= 0 ? AppTheme.owedGreen : AppTheme.oweRed,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 80,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(balances.length, (i) {
                final ratio = (balances[i].abs() / maxVal).clamp(0.05, 1.0);
                final isPositive = balances[i] >= 0;
                return Expanded(
                  child: Tooltip(
                    message: '${labels[i]}: ₹${balances[i].toStringAsFixed(0)}',
                    child: Container(
                      margin: EdgeInsets.symmetric(
                        horizontal: balances.length > 15 ? 0.5 : 2,
                      ),
                      height: 80 * ratio,
                      decoration: BoxDecoration(
                        color: isPositive
                            ? AppTheme.owedGreen.withValues(alpha: 0.7)
                            : AppTheme.oweRed.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (labels.isNotEmpty)
                Text(labels.first,
                    style: GoogleFonts.inter(
                        fontSize: 10, color: Colors.grey[500])),
              if (labels.length > 1)
                Text(labels.last,
                    style: GoogleFonts.inter(
                        fontSize: 10, color: Colors.grey[500])),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDebtList(List<Debt> debts) {
    if (debts.isEmpty) {
      return Center(
        child: Text(
          'No debts',
          style: GoogleFonts.inter(fontSize: 15, color: Colors.grey),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadDebts,
      child: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: debts.length,
        itemBuilder: (context, i) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DebtTile(
              debt: debts[i],
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DebtDetailScreen(
                      debt: debts[i],
                      person: widget.person,
                    ),
                  ),
                );
                _loadDebts();
              },
            ),
          );
        },
      ),
    );
  }
}

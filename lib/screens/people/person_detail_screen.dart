import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/expense_split.dart';
import '../../models/ledger.dart';
import '../../models/person.dart';
import '../../services/ledger_controller.dart';
import '../../widgets/debt_tile.dart';
import '../../widgets/person_avatar.dart';
import '../debts/add_debt_screen.dart';

class PersonDetailScreen extends StatelessWidget {
  const PersonDetailScreen({super.key, required this.person});
  final Person person;

  Future<void> _delete(BuildContext context) async {
    final ledger = LedgerScope.read(context);
    final version = ledger.snapshot!.version;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Delete person?'),
                content: Text(
                    'Delete ${person.name} and their entire transaction history?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete'))
                ]));
    if (ok != true || !context.mounted) return;
    try {
      await ledger.change((book) {
        book.entries.removeWhere((_, entry) => entry.personId == person.id);
        book.people.remove(person.id);
      }, expected: version);
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    if (!ledger.book.people.containsKey(person.id)) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('Person removed')));
    }
    final history = ledger.book.history(person.id);
    final balance = ledger.book.balances[person.id] ?? 0;
    void add({bool repayment = false, bool settle = false}) => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => AddDebtScreen(
                preselectedPerson: person,
                repayment: repayment,
                settle: settle)));
    return Scaffold(
        appBar: AppBar(title: Text(person.name), actions: [
          PopupMenuButton(
              itemBuilder: (_) => const [
                    PopupMenuItem(value: 'delete', child: Text('Delete person'))
                  ],
              onSelected: (_) => _delete(context)),
        ]),
        floatingActionButton: FloatingActionButton.extended(
            heroTag: 'add_debt_person',
            onPressed: add,
            icon: const Icon(Icons.add),
            label: const Text('Add Debt')),
        body: RefreshIndicator(
            onRefresh: ledger.refresh,
            child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
                itemCount: history.length + 1,
                itemBuilder: (context, i) {
                  if (i > 0) {
                    return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: DebtTile(entry: history[i - 1]));
                  }
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: PersonAvatar(
                                initials: person.initials,
                                colorIndex: person.avatarColorIndex),
                            title: Text(
                                Ledger.describeBalance(person.name, balance),
                                style: Theme.of(context).textTheme.titleLarge),
                            subtitle: person.phone == null
                                ? null
                                : Text(person.phone!)),
                        if (balance != 0)
                          Wrap(spacing: 8, children: [
                            FilledButton.icon(
                                onPressed: () => add(repayment: true),
                                icon: const Icon(Icons.payments_outlined),
                                label: const Text('Record repayment')),
                            TextButton(
                                onPressed: () =>
                                    add(repayment: true, settle: true),
                                child: const Text('Settle up'))
                          ]),
                        if (history.isNotEmpty)
                          _BalanceHistory(history: history),
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text('Transactions (${history.length})',
                                style:
                                    Theme.of(context).textTheme.titleMedium)),
                        if (history.isEmpty) const Text('No transactions yet.'),
                      ]);
                })));
  }
}

class _BalanceHistory extends StatelessWidget {
  const _BalanceHistory({required this.history});
  final List<LedgerEntry> history;
  @override
  Widget build(BuildContext context) {
    var running = 0;
    final points = [
      for (final e in history.reversed)
        (date: e.date, balance: running += e.signedPaise)
    ];
    final peak = points.fold(1, (v, p) => max(v, p.balance.abs()));
    final date = DateFormat('d MMM, h:mm a');
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Balance History'),
                Text(formatPaise(running))
              ]),
              const SizedBox(height: 10),
              SizedBox(
                  height: 72,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final p in points)
                          Expanded(
                              child: Tooltip(
                                  message:
                                      '${date.format(p.date)}: ${formatPaise(p.balance)}',
                                  child: Container(
                                      height:
                                          max(2, 72 * p.balance.abs() / peak),
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 0.5),
                                      color: p.balance < 0
                                          ? AppTheme.oweRed
                                          : AppTheme.owedGreen)))
                      ])),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(DateFormat.MMMd().format(points.first.date)),
                Text(DateFormat.MMMd().format(points.last.date))
              ]),
            ])));
  }
}

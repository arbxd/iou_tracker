import 'package:material_ui/material_ui.dart';

import '../../config/theme.dart';
import '../../models/ledger.dart';
import '../../models/person.dart';
import '../../services/ledger_controller.dart';
import '../../utils/money_format.dart';
import '../../widgets/balance_chart.dart';
import '../../widgets/debt_tile.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/ui_kit.dart';
import '../debts/add_debt_screen.dart';
import 'statement_actions.dart';

class PersonDetailScreen extends StatelessWidget {
  const PersonDetailScreen({super.key, required this.person});
  final Person person;

  Future<void> _delete(BuildContext context, int count, int balance) async {
    final ledger = LedgerScope.read(context);
    final version = ledger.snapshot!.version;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${person.name}?'),
        content: Text(
          'This deletes ${person.name} and $count '
          'transaction${count == 1 ? '' : 's'}.'
          '${balance == 0 ? '' : ' The open balance (${Ledger.describeBalance(person.name, balance)}) will be lost.'}'
          ' You can undo this straight after.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final removed = ledger.book.history(person.id).toList();
    try {
      await ledger.change((book) {
        book.entries.removeWhere((_, entry) => entry.personId == person.id);
        book.people.remove(person.id);
      }, expected: version);
      if (context.mounted) Navigator.pop(context);
      showUndoSnackBar(messenger, 'Deleted ${person.name}',
          () => ledger.undoDelete(person: person, entries: removed));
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
    final current = ledger.book.people[person.id];
    if (current == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.person_off_outlined,
          title: 'Person removed',
        ),
      );
    }
    final history = ledger.book.history(current.id);
    final balance = ledger.book.balances[current.id] ?? 0;
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    void add({bool repayment = false, bool settle = false}) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddDebtScreen(
          preselectedPerson: current,
          repayment: repayment,
          settle: settle,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(current.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (balance > 0)
            IconButton(
              tooltip: 'Send a reminder',
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: () => showReminder(context, ledger.book, current),
            ),
          PopupMenuButton<String>(
            tooltip: 'More',
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'statement', child: Text('Export statement (CSV)')),
              PopupMenuItem(value: 'delete', child: Text('Delete person')),
            ],
            onSelected: (value) => value == 'statement'
                ? exportStatement(context, ledger.book, person: current)
                : _delete(context, history.length, balance),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_debt_person',
        onPressed: add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add debt'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final insets = pageInsets(constraints.maxWidth, top: 8, bottom: 96);
          return RefreshIndicator(
            onRefresh: ledger.refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    insets.left,
                    insets.top,
                    insets.right,
                    0,
                  ),
                  sliver: SliverList.list(
                    children: [
                      Row(
                        children: [
                          PersonAvatar(
                            initials: current.initials,
                            colorIndex: current.avatarColorIndex,
                            size: 52,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  Ledger.describeBalance(current.name, balance),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: colors.forBalance(balance, scheme),
                                    fontFeatures: Ui.tabular,
                                  ),
                                ),
                                if (current.phone != null)
                                  Text(
                                    current.phone!,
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
                      if (balance != 0) ...[
                        const SizedBox(height: 14),
                        _PersonActions(
                          onRepayment: () => add(repayment: true),
                          onSettle: () => add(repayment: true, settle: true),
                          settleHint:
                              'Records a repayment of ${formatMoney(balance.abs())}',
                        ),
                      ],
                      if (history.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        BalanceChart(history: history),
                      ],
                      SectionHeader('Transactions (${history.length})'),
                      if (history.isEmpty)
                        const EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'No transactions yet',
                          message:
                              'Tap Add debt to record what you lent or '
                              'borrowed.',
                        ),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    insets.left,
                    0,
                    insets.right,
                    insets.bottom,
                  ),
                  sliver: SliverList.builder(
                    itemCount: history.length,
                    itemBuilder: (context, i) => GroupedRow(
                      first: i == 0,
                      last: i == history.length - 1,
                      child: DebtTile(entry: history[i]),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Record repayment and Settle up.
class _PersonActions extends StatelessWidget {
  const _PersonActions({
    required this.onRepayment,
    required this.onSettle,
    required this.settleHint,
  });
  final VoidCallback onRepayment;
  final VoidCallback onSettle;
  final String settleHint;

  @override
  Widget build(BuildContext context) => ButtonPair(
        first: FilledButton.icon(
          onPressed: onRepayment,
          icon: const Icon(Icons.payments_outlined),
          label: const Text('Record repayment'),
        ),
        second: Tooltip(
          message: settleHint,
          child: OutlinedButton.icon(
            onPressed: onSettle,
            icon: const Icon(Icons.done_all_rounded),
            label: const Text('Settle up'),
          ),
        ),
      );
}

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/expense_split.dart';
import '../models/ledger.dart';
import '../screens/debts/debt_detail_screen.dart';

/// Shared by Recent Activity and the person's transaction history.
class DebtTile extends StatelessWidget {
  const DebtTile({super.key, required this.entry, this.personName});
  final LedgerEntry entry;
  final String? personName;

  Future<void> _actions(BuildContext context) async {
    final action = await showModalBottomSheet<EntryAction>(
        context: context,
        builder: (ctx) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  title: Text(
                      '${entry.kind.label} · ${formatPaise(entry.amountPaise)}')),
              ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Edit'),
                  onTap: () => Navigator.pop(ctx, EntryAction.edit)),
              ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Delete'),
                  onTap: () => Navigator.pop(ctx, EntryAction.delete)),
            ])));
    if (action == null || !context.mounted) return;
    await applyEntryAction(context, entry.id, action);
  }

  @override
  Widget build(BuildContext context) {
    final positive = entry.signedPaise > 0;
    final color = positive ? AppTheme.owedGreen : AppTheme.oweRed;
    return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onLongPress: () => _actions(context),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => DebtDetailScreen(entryId: entry.id))),
          leading: Icon(
              entry.kind.isRepayment
                  ? Icons.payments_outlined
                  : positive
                      ? Icons.call_received
                      : Icons.call_made,
              color: color),
          title: Text(personName ?? entry.note ?? entry.kind.label,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              '${entry.kind.label}${personName != null && entry.note != null ? ' · ${entry.note}' : ''}\n${DateFormat('d MMM yyyy, h:mm a').format(entry.date)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
          trailing: Text(
              '${positive ? '+' : '-'}${formatPaise(entry.amountPaise)}',
              style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        ));
  }
}

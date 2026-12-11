import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../models/ledger.dart';
import '../../models/expense_split.dart';
import '../../services/ledger_controller.dart';
import 'add_debt_screen.dart';

enum EntryAction { edit, delete }

Future<bool> applyEntryAction(
    BuildContext context, String entryId, EntryAction action) async {
  final ledger = LedgerScope.read(context);
  final entry = ledger.book.entries[entryId];
  if (entry == null) return false;
  final version = ledger.snapshot!.version;
  if (action == EntryAction.edit) {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => AddDebtScreen(entry: entry, editVersion: version)));
    return false;
  }
  final name = ledger.book.people[entry.personId]!.name;
  final after = ledger.book.balances[entry.personId]! - entry.signedPaise;
  final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: const Text('Delete transaction?'),
              content: Text(
                  'Delete ${entry.kind.label.toLowerCase()} · ${formatPaise(entry.amountPaise)} for $name?'
                  '${entry.splitGroupId == null ? '' : ' Only this split share will be removed.'}\n\nBalance afterwards: ${Ledger.describeBalance(name, after)}.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Delete'))
              ]));
  if (confirmed != true || !context.mounted) return false;
  try {
    await ledger.change((book) {
      book.entries.remove(entry.id);
    }, expected: version);
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    return false;
  }
}

class DebtDetailScreen extends StatelessWidget {
  const DebtDetailScreen({super.key, required this.entryId});
  final String entryId;
  @override
  Widget build(BuildContext context) {
    final book = LedgerScope.of(context).book;
    final entry = book.entries[entryId];
    if (entry == null) {
      return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('Transaction removed')));
    }
    final person = book.people[entry.personId]!;
    final date = DateFormat('d MMM yyyy, h:mm a');
    return Scaffold(
        appBar: AppBar(title: const Text('Transaction details'), actions: [
          PopupMenuButton<EntryAction>(
              tooltip: 'Transaction actions',
              itemBuilder: (_) => const [
                    PopupMenuItem(value: EntryAction.edit, child: Text('Edit')),
                    PopupMenuItem(
                        value: EntryAction.delete, child: Text('Delete'))
                  ],
              onSelected: (action) async {
                final removed =
                    await applyEntryAction(context, entry.id, action);
                if (removed && context.mounted) Navigator.pop(context);
              }),
        ]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text(person.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(formatPaise(entry.amountPaise),
              style: Theme.of(context).textTheme.headlineLarge),
          Text(
              '${entry.kind.label}${entry.splitGroupId == null ? '' : ' · Split share'}'),
          if (entry.note != null)
            ListTile(
                leading: const Icon(Icons.notes), title: Text(entry.note!)),
          ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(date.format(entry.date))),
          if (entry.dueDate != null)
            ListTile(
                leading: const Icon(Icons.event),
                title:
                    Text('Due ${DateFormat.yMMMd().format(entry.dueDate!)}')),
          const Divider(),
          ListTile(
              title: const Text('Current balance'),
              subtitle: Text(Ledger.describeBalance(
                  person.name, book.balances[person.id]!))),
        ]));
  }
}

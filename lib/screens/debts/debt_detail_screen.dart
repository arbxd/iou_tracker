import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/theme.dart';
import '../../models/ledger.dart';
import '../../services/ledger_controller.dart';
import '../../utils/money_format.dart';
import '../../widgets/debt_tile.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/ui_kit.dart';
import '../people/person_detail_screen.dart';
import 'add_debt_screen.dart';

enum EntryAction { edit, delete }

/// Edits, or deletes after a confirmation that shows the balance afterwards.
/// Returns true when the entry was deleted.
Future<bool> applyEntryAction(
  BuildContext context,
  String entryId,
  EntryAction action,
) async {
  final ledger = LedgerScope.read(context);
  final entry = ledger.book.entries[entryId];
  if (entry == null) return false;
  final version = ledger.snapshot!.version;
  if (action == EntryAction.edit) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddDebtScreen(entry: entry, editVersion: version),
      ),
    );
    return false;
  }
  final name = ledger.book.people[entry.personId]!.name;
  final after = safeAdd(
    ledger.book.balances[entry.personId]!,
    -entry.signedPaise,
  );
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete transaction?'),
      content: Text(
        'Delete ${entry.kind.label.toLowerCase()} · ${formatMoney(entry.amountPaise)} for $name?'
        '${entry.splitGroupId == null ? '' : ' Only this split share will be removed.'}\n\nBalance afterwards: ${Ledger.describeBalance(name, after)}.',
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
  if (confirmed != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ledger.change((book) {
      book.entries.remove(entry.id);
    }, expected: version);
    showUndoSnackBar(
      messenger,
      'Deleted ${entry.kind.label.toLowerCase()} · '
      '${formatMoney(entry.amountPaise)} for $name',
      () => ledger.undoDelete(entries: [entry]),
    );
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not delete: $e')));
    }
    return false;
  }
}

class DebtDetailScreen extends StatelessWidget {
  const DebtDetailScreen({super.key, required this.entryId});
  final String entryId;

  Future<void> _act(BuildContext context, EntryAction action) async {
    final removed = await applyEntryAction(context, entryId, action);
    if (removed && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final book = LedgerScope.of(context).book;
    final entry = book.entries[entryId];
    if (entry == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'Transaction removed',
        ),
      );
    }
    final person = book.people[entry.personId]!;
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final positive = entry.signedPaise > 0;
    final accent = positive ? colors.positive : colors.negative;
    final balance = book.balances[person.id]!;
    final today = DateUtils.dateOnly(DateTime.now());
    final overdue =
        entry.dueDate != null &&
        entry.dueDate!.isBefore(today) &&
        book.unpaidLoans.containsKey(entry.id);
    final splitShares = entry.splitGroupId == null
        ? const <LedgerEntry>[]
        : (book.entries.values
              .where(
                (e) => e.splitGroupId == entry.splitGroupId && e.id != entry.id,
              )
              .toList()
            ..sort(
              (a, b) => (book.people[a.personId]?.name ?? '').compareTo(
                book.people[b.personId]?.name ?? '',
              ),
            ));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaction'),
        actions: [
          PopupMenuButton<EntryAction>(
            tooltip: 'Transaction actions',
            itemBuilder: (_) => const [
              PopupMenuItem(value: EntryAction.edit, child: Text('Edit')),
              PopupMenuItem(value: EntryAction.delete, child: Text('Delete')),
            ],
            onSelected: (action) => _act(context, action),
          ),
        ],
      ),
      body: PageList(
        top: 8,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: positive ? colors.positiveSoft : colors.negativeSoft,
                  borderRadius: BorderRadius.circular(Ui.radius),
                ),
                child: Icon(
                  entry.kind.isRepayment
                      ? Icons.payments_outlined
                      : positive
                      ? Icons.north_east_rounded
                      : Icons.south_west_rounded,
                  color: accent,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        entry.kind.label,
                        if (entry.splitGroupId != null) 'Split share',
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatMoney(entry.amountPaise),
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                          fontFeatures: Ui.tabular,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (entry.note != null) ...[
            const SizedBox(height: 8),
            Text(
              entry.note!,
              style: TextStyle(fontSize: 16, color: scheme.onSurface),
            ),
          ],
          const SizedBox(height: 16),
          TileGroup(
            children: [
              ListTile(
                leading: PersonAvatar(
                  initials: person.initials,
                  colorIndex: person.avatarColorIndex,
                  size: 36,
                ),
                title: Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  'Now: ${Ledger.describeBalance(person.name, balance)}',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PersonDetailScreen(person: person),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.schedule_rounded),
                title: Text(
                  DateFormat('d MMM yyyy, h:mm a').format(entry.date),
                ),
                subtitle: const Text('When'),
              ),
              if (entry.dueDate != null)
                ListTile(
                  leading: Icon(
                    Icons.event_outlined,
                    color: overdue ? colors.warning : null,
                  ),
                  title: Text(
                    DateFormat('d MMM yyyy').format(entry.dueDate!),
                    style: TextStyle(color: overdue ? colors.warning : null),
                  ),
                  subtitle: Text(overdue ? 'Overdue' : 'Due date'),
                ),
            ],
          ),
          if (splitShares.isNotEmpty) ...[
            SectionHeader('Others in this split (${splitShares.length})'),
            TileGroup(
              children: [
                for (final e in splitShares)
                  DebtTile(entry: e, personName: book.people[e.personId]?.name),
              ],
            ),
          ],
          const SizedBox(height: 20),
          ButtonPair(
            first: OutlinedButton.icon(
              onPressed: () => _act(context, EntryAction.edit),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit transaction'),
            ),
            second: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
              onPressed: () => _act(context, EntryAction.delete),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete transaction'),
            ),
          ),
        ],
      ),
    );
  }
}

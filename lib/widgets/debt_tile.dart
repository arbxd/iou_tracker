import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/ledger.dart';
import '../screens/debts/debt_detail_screen.dart';
import 'ui_kit.dart';
import '../utils/money_format.dart';

/// One transaction as a list row: Recent Activity, a person's history and
/// the full history screen. Tap opens details; long-press offers Edit and
/// Delete. Rows are plain; callers group them with [TileGroup].
class DebtTile extends StatelessWidget {
  const DebtTile({super.key, required this.entry, this.personName});
  final LedgerEntry entry;

  /// Shown as the title when the list mixes people; null on a person's page.
  final String? personName;

  Future<void> _actions(BuildContext context) async {
    final action = await showModalBottomSheet<EntryAction>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                '${entry.kind.label} · ${formatMoney(entry.amountPaise)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: personName == null ? null : Text(personName!),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () => Navigator.pop(ctx, EntryAction.edit),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete'),
              onTap: () => Navigator.pop(ctx, EntryAction.delete),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    await applyEntryAction(context, entry.id, action);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final positive = entry.signedPaise > 0;
    final color = positive ? colors.positive : colors.negative;
    final when = DateFormat('d MMM yyyy, h:mm a').format(entry.date);
    final title = personName ?? entry.note ?? entry.kind.label;
    final detail = [
      entry.kind.label,
      if (entry.splitGroupId != null) 'Split',
      if (personName != null && entry.note != null) entry.note!,
    ].join(' · ');
    final amount = formatMoney(
      positive ? entry.amountPaise : -entry.amountPaise,
      signed: true,
    );
    void open() => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DebtDetailScreen(entryId: entry.id)),
    );
    return Semantics(
      button: true,
      onTap: open,
      onLongPress: () => _actions(context),
      label: '$title. $detail. $amount. $when',
      hint: 'Double tap for details, long press to edit or delete',
      excludeSemantics: true,
      child: InkWell(
        onLongPress: () => _actions(context),
        onTap: open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: LayoutBuilder(
              builder: (context, row) => Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: positive
                          ? colors.positiveSoft
                          : colors.negativeSoft,
                      borderRadius: BorderRadius.circular(Ui.radiusSmall),
                    ),
                    child: Icon(
                      entry.kind.isRepayment
                          ? Icons.payments_outlined
                          : positive
                          ? Icons.north_east_rounded
                          : Icons.south_west_rounded,
                      size: 20,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$detail\n$when',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  RowAmount(
                    rowWidth: row.maxWidth,
                    child: Text(
                      amount,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: color,
                        fontFeatures: Ui.tabular,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded, outlined group of rows separated by hairlines: one container
/// per list instead of one card per row.
class TileGroup extends StatelessWidget {
  const TileGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(indent: 66),
            child,
          ],
        ],
      ),
    );
  }
}

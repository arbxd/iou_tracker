import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/ledger.dart';
import '../../models/person.dart';
import '../../services/accounts.dart';
import '../../services/ledger_controller.dart';
import '../../services/ledger_encryption.dart';
import '../../utils/money_format.dart';
import '../../widgets/balance_card.dart';
import '../../widgets/debt_tile.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/ui_kit.dart';
import '../debts/add_debt_screen.dart';
import '../debts/split_expense_screen.dart';
import '../history/transaction_history_screen.dart';
import '../people/add_person_sheet.dart';
import '../people/person_detail_screen.dart';
import '../settings/backup_actions.dart';

/// A person whose loans are past their due date and who still owes money.
class OverdueBalance {
  const OverdueBalance(this.personId, this.paise, this.since);
  final String personId;

  /// What they still owe, capped at the overdue loans' total.
  final int paise;

  /// The earliest missed due date.
  final DateTime since;
}

/// People who still owe you and have a loan whose due date has passed.
List<OverdueBalance> overdueBalances(Ledger book, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final overdue = <String, (int, DateTime)>{};
  for (final e in book.entries.values) {
    final due = e.dueDate;
    if (e.kind != EntryKind.lent || due == null || !due.isBefore(today)) {
      continue;
    }
    final (sum, since) = overdue[e.personId] ?? (0, due);
    overdue[e.personId] = (
      sum + e.amountPaise,
      due.isBefore(since) ? due : since,
    );
  }
  final balances = book.balances;
  final result = [
    for (final MapEntry(key: id, value: (sum, since)) in overdue.entries)
      if ((balances[id] ?? 0) > 0)
        OverdueBalance(id, balances[id]! < sum ? balances[id]! : sum, since),
  ]..sort((a, b) => a.since.compareTo(b.since));
  return result;
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static const _recentCount = 8;

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    final book = ledger.book;
    final history = book.history();
    final recent = history.take(_recentCount).toList();
    final balances = book.balances.values;
    final owed = balances.where((v) => v > 0).fold(0, (sum, v) => sum + v);
    final owe = balances.where((v) => v < 0).fold(0, (sum, v) => sum - v);
    final overdue = overdueBalances(book, DateTime.now());

    void push(Widget screen) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

    return Scaffold(
      appBar: AppBar(
        title: const Text('IOU Tracker'),
        actions: const [_BackupStatusIcon(), SizedBox(width: 8)],
      ),
      body: PageList(
        onRefresh: ledger.refresh,
        children: [
          if (ledger.loadError != null) ...[
            ErrorBanner(
              message:
                  'Could not reload your ledger. Showing what was '
                  'loaded before.',
              onRetry: ledger.refresh,
            ),
            const SizedBox(height: 12),
          ],
          ValueListenableBuilder(
            valueListenable: unreadableLedgerSetAside,
            builder: (context, setAside, _) => setAside && book.people.isEmpty
                ? const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: ErrorBanner(
                      message:
                          'This phone could no longer unlock the IOU data '
                          'saved on it, so the app started empty. Restore '
                          'your Google Drive backup or a backup file from '
                          'Settings → Backup & restore.',
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          BalanceCard(owedToYouPaise: owed, youOwePaise: owe),
          const SizedBox(height: 16),
          _QuickActions(
            actions: [
              _Action(
                Icons.add_rounded,
                'Add debt',
                () => push(const AddDebtScreen()),
                primary: true,
              ),
              _Action(
                Icons.call_split_rounded,
                'Split',
                () => push(const SplitExpenseScreen()),
              ),
              _Action(
                Icons.payments_outlined,
                'Repayment',
                () => push(const AddDebtScreen(repayment: true)),
              ),
              _Action(
                Icons.person_add_alt_1_outlined,
                'Person',
                () => showAddPersonSheet(context),
              ),
            ],
          ),
          if (overdue.isNotEmpty) ...[
            const SectionHeader('Overdue'),
            TileGroup(
              children: [
                for (final o in overdue.take(3))
                  _OverdueRow(overdue: o, person: book.people[o.personId]!),
              ],
            ),
          ],
          SectionHeader(
            'Recent activity',
            action: history.isEmpty
                ? null
                : TextButton(
                    onPressed: () => push(const TransactionHistoryScreen()),
                    child: Text(
                      history.length > _recentCount
                          ? 'View all (${history.length})'
                          : 'View all',
                    ),
                  ),
          ),
          if (ledger.isEmpty) const _RestoreCard(),
          if (recent.isEmpty)
            EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions yet',
              message: book.people.isEmpty
                  ? 'Add a person, then record what you lent or borrowed.'
                  : 'Record what you lent or borrowed.',
            )
          else
            TileGroup(
              children: [
                for (final entry in recent)
                  DebtTile(
                    entry: entry,
                    personName: book.people[entry.personId]?.name,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Action {
  const _Action(this.icon, this.label, this.onTap, {this.primary = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
}

/// Four actions in a row, or a 2×2 grid on narrow screens / large text.
class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.actions});
  final List<_Action> actions;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth / textScale >= 330 ? 4 : 2;
        const gap = 8.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final a in actions)
              SizedBox(
                width: width,
                child: _QuickActionButton(action: a),
              ),
          ],
        );
      },
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({required this.action});
  final _Action action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = action.primary ? scheme.primary : scheme.surfaceContainerLow;
    final fg = action.primary ? scheme.onPrimary : scheme.onSurface;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: action.label,
      onTap: action.onTap,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ui.radius),
          side: action.primary
              ? BorderSide.none
              : BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: action.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    action.icon,
                    size: 22,
                    color: action.primary ? fg : scheme.primary,
                  ),
                  const SizedBox(height: 6),
                  // One line: with large system text, shrink a long label
                  // slightly rather than break it mid-word.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      action.label,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: fg,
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

class _OverdueRow extends StatelessWidget {
  const _OverdueRow({required this.overdue, required this.person});
  final OverdueBalance overdue;
  final Person person;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final scheme = Theme.of(context).colorScheme;
    final due = DateFormat('d MMM').format(overdue.since);
    return LayoutBuilder(
      builder: (context, row) => ListTile(
        minTileHeight: 64,
        leading: PersonAvatar(
          initials: person.initials,
          colorIndex: person.avatarColorIndex,
          size: 38,
        ),
        title: Text(
          person.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        subtitle: Row(
          children: [
            Icon(Icons.schedule_rounded, size: 14, color: colors.warning),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'Was due $due',
                style: TextStyle(color: colors.warning),
              ),
            ),
          ],
        ),
        trailing: RowAmount(
          rowWidth: row.maxWidth,
          fraction: 0.4,
          child: Text(
            formatMoney(overdue.paise),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.positive,
              fontFeatures: Ui.tabular,
            ),
          ),
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => PersonDetailScreen(person: person)),
        ),
      ),
    );
  }
}

/// A small cloud icon in the app bar: backups on, pending, paused or off.
class _BackupStatusIcon extends StatelessWidget {
  const _BackupStatusIcon();

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        if (accounts.google == null) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final (icon, label, color) = ledger.backupNeedsTap
            ? (
                Icons.cloud_off_outlined,
                'Backups paused. Open Settings to resume.',
                context.appColors.warning,
              )
            : ledger.backupMessage != null
            ? (
                Icons.sync_problem_outlined,
                'Backup needs attention. See Settings.',
                scheme.error,
              )
            : ledger.hasUnbackedChanges
            ? (
                Icons.cloud_upload_outlined,
                'Changes waiting to back up',
                scheme.onSurfaceVariant,
              )
            : (
                Icons.cloud_done_outlined,
                'Backed up to Google Drive',
                scheme.onSurfaceVariant,
              );
        return Tooltip(
          message: label,
          child: Semantics(
            label: label,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Icon(icon, color: color, size: 22),
            ),
          ),
        );
      },
    );
  }
}

/// Shown while the ledger is empty, for someone moving to a new device.
class _RestoreCard extends StatelessWidget {
  const _RestoreCard();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: accounts,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Used IOU Tracker before?',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Restore your people and transactions from a backup.',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (Accounts.supportsGoogle || accounts.google != null)
                      FilledButton.tonalIcon(
                        onPressed: () => BackupActions.turnOnGoogle(context),
                        icon: const Icon(Icons.cloud_download_outlined),
                        label: Text(
                          accounts.google == null
                              ? 'From Google Drive'
                              : 'Check Google Drive',
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => BackupActions.import(context),
                      icon: const Icon(Icons.file_open_outlined),
                      label: const Text('From a backup file'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

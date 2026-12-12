import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/person.dart';
import '../../services/ledger_controller.dart';
import '../../utils/money_format.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/ui_kit.dart';
import 'add_person_sheet.dart';
import 'person_detail_screen.dart';

enum PeopleFilter {
  all('All'),
  owesYou('Owe you'),
  youOwe('You owe'),
  settled('Settled');

  const PeopleFilter(this.label);
  final String label;

  bool matches(int balance) => switch (this) {
    all => true,
    owesYou => balance > 0,
    youOwe => balance < 0,
    settled => balance == 0,
  };
}

class PeopleListScreen extends StatefulWidget {
  const PeopleListScreen({super.key});

  @override
  State<PeopleListScreen> createState() => _PeopleListScreenState();
}

class _PeopleListScreenState extends State<PeopleListScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  PeopleFilter _filter = PeopleFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = LedgerScope.of(context);
    final balances = ledger.book.balances;
    final everyone = ledger.book.people.values;
    final query = _searchQuery.trim().toLowerCase();
    final filtered =
        everyone
            .where(
              (p) =>
                  _filter.matches(balances[p.id]!) &&
                  (query.isEmpty ||
                      p.name.toLowerCase().contains(query) ||
                      (p.phone?.contains(query) ?? false)),
            )
            .toList()
          // Biggest amounts first (either direction); settled people sink to the
          // bottom. Equal amounts fall back to name order.
          ..sort((a, b) {
            final byAmount = balances[b.id]!.abs().compareTo(
              balances[a.id]!.abs(),
            );
            if (byAmount != 0) return byAmount;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });
    // Names used more than once get extra detail so they can be told apart.
    final nameCounts = <String, int>{};
    for (final p in everyone) {
      final key = p.name.trim().toLowerCase();
      nameCounts[key] = (nameCounts[key] ?? 0) + 1;
    }
    int count(PeopleFilter f) =>
        everyone.where((p) => f.matches(balances[p.id]!)).length;

    return Scaffold(
      appBar: AppBar(title: const Text('People')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_person',
        onPressed: () => showAddPersonSheet(context),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add person'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Room at the bottom so the button never covers the last row.
          final insets = pageInsets(constraints.maxWidth, top: 0, bottom: 96);
          return RefreshIndicator(
            onRefresh: ledger.refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(insets.left, 4, insets.right, 8),
                  sliver: SliverList.list(
                    children: [
                      if (everyone.isNotEmpty) ...[
                        TextField(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _searchQuery = v),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search people',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Clear search',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final f in PeopleFilter.values)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text('${f.label} · ${count(f)}'),
                                    selected: _filter == f,
                                    onSelected: (_) =>
                                        setState(() => _filter = f),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: everyone.isEmpty
                        ? const EmptyState(
                            icon: Icons.people_outline_rounded,
                            title: 'No people yet',
                            message:
                                'Add the people you lend to or borrow '
                                'from. Tap Add person to start.',
                          )
                        : EmptyState(
                            icon: Icons.search_off_rounded,
                            title: query.isEmpty
                                ? 'Nobody here'
                                : 'No one matches "${_searchQuery.trim()}"',
                            message: query.isEmpty
                                ? 'No one is in this group right now.'
                                : 'Check the spelling or search by phone number.',
                            action: TextButton(
                              onPressed: () => setState(() {
                                _searchController.clear();
                                _searchQuery = '';
                                _filter = PeopleFilter.all;
                              }),
                              child: const Text('Show everyone'),
                            ),
                          ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      insets.left,
                      0,
                      insets.right,
                      insets.bottom,
                    ),
                    sliver: SliverList.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final person = filtered[i];
                        return GroupedRow(
                          first: i == 0,
                          last: i == filtered.length - 1,
                          indent: 72,
                          child: _PersonTile(
                            person: person,
                            balance: balances[person.id]!,
                            sharedName:
                                nameCounts[person.name.trim().toLowerCase()]! >
                                1,
                          ),
                        );
                      },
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

/// One row of the People list. Its own widget so it reads the theme from its
/// own context and repaints when the theme changes, even while its tab is
/// offstage in the home shell's IndexedStack.
class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.person,
    required this.balance,
    this.sharedName = false,
  });

  final Person person;
  final int balance;

  /// Another person has the same name: always show something to tell them
  /// apart.
  final bool sharedName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final detail =
        person.phone ??
        (sharedName
            ? 'Added ${DateFormat('d MMM yyyy').format(person.createdAt)}'
            : null);
    final status = balance > 0
        ? 'owes you'
        : balance < 0
        ? 'you owe'
        : 'Settled';
    return Semantics(
      button: true,
      excludeSemantics: true,
      label:
          '${person.name}${detail == null ? '' : ', $detail'}. '
          '${balance == 0 ? 'Settled' : '$status ${formatMoney(balance.abs())}'}',
      onTap: () => _open(context),
      child: InkWell(
        onTap: () => _open(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: LayoutBuilder(
              builder: (context, row) => Row(
                children: [
                  PersonAvatar(
                    initials: person.initials,
                    colorIndex: person.avatarColorIndex,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          person.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        if (detail != null)
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (balance != 0)
                    RowAmount(
                      rowWidth: row.maxWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatMoney(balance, signed: true),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: colors.forBalance(balance, scheme),
                              fontFeatures: Ui.tabular,
                            ),
                          ),
                          Text(
                            status,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Text(
                      status,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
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

  void _open(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => PersonDetailScreen(person: person)),
  );
}

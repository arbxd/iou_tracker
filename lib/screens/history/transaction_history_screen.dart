import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../models/ledger.dart';
import '../../models/person.dart';
import '../../services/ledger_controller.dart';
import '../../widgets/debt_tile.dart';
import '../../widgets/ui_kit.dart';

/// Which transactions the history shows.
enum HistoryType {
  all('All'),
  lent('Lent'),
  borrowed('Borrowed'),
  repayments('Repayments'),
  splits('Splits');

  const HistoryType(this.label);
  final String label;

  bool matches(LedgerEntry e) => switch (this) {
    all => true,
    lent => e.kind == EntryKind.lent,
    borrowed => e.kind == EntryKind.borrowed,
    repayments => e.kind.isRepayment,
    splits => e.splitGroupId != null,
  };
}

/// Filters [history] (newest first, as [Ledger.history] returns it).
/// Searches names, notes, kinds and amounts.
List<LedgerEntry> filterHistory(
  List<LedgerEntry> history,
  Map<String, Person> people, {
  String query = '',
  HistoryType type = HistoryType.all,
  String? personId,
  DateTimeRange? range,
}) {
  final q = query.trim().toLowerCase();
  // Everything that depends only on the query is worked out once, not per
  // transaction: this runs over the whole history on every keystroke.
  final digits = q.replaceAll(RegExp(r'[₹,\s]'), '');
  final byAmount =
      digits.isNotEmpty && RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(digits);
  final named = {
    for (final p in people.values)
      if (p.name.toLowerCase().contains(q)) p.id,
  };
  final kinds = {
    for (final k in EntryKind.values)
      if (k.label.toLowerCase().contains(q)) k,
  };
  final end = range?.end.add(const Duration(days: 1));
  return [
    for (final e in history)
      if (type.matches(e) &&
          (personId == null || e.personId == personId) &&
          (range == null ||
              (!e.date.isBefore(range.start) && e.date.isBefore(end!))) &&
          (q.isEmpty ||
              named.contains(e.personId) ||
              kinds.contains(e.kind) ||
              (e.note?.toLowerCase().contains(q) ?? false) ||
              (byAmount && plainAmount(e.amountPaise).startsWith(digits))))
        e,
  ];
}

/// [paise] the way people type it: no symbol or grouping, and no .00 for
/// whole rupees (₹1,250.50 → 1250.50, ₹300 → 300).
String plainAmount(int paise) {
  final rupees = paise ~/ 100, rest = paise % 100;
  return rest == 0 ? '$rupees' : '$rupees.${rest.toString().padLeft(2, '0')}';
}

class TransactionHistoryScreen extends StatefulWidget {
  const TransactionHistoryScreen({super.key, this.personId});

  /// Starts filtered to one person.
  final String? personId;

  @override
  State<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState extends State<TransactionHistoryScreen> {
  final _search = TextEditingController();
  HistoryType _type = HistoryType.all;
  String? _personId;
  DateTimeRange? _range;

  @override
  void initState() {
    super.initState();
    _personId = widget.personId;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _range,
      helpText: 'Show transactions between',
    );
    if (range != null && mounted) setState(() => _range = range);
  }

  Future<void> _pickPerson(List<Person> people) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Show transactions with'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, ''),
            child: const Text('Everyone'),
          ),
          for (final p in people)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, p.id),
              child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    );
    if (picked != null && mounted) {
      setState(() => _personId = picked.isEmpty ? null : picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = LedgerScope.of(context).book;
    final people = book.people.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (_personId != null && !book.people.containsKey(_personId)) {
      _personId = null;
    }
    final entries = filterHistory(
      book.history(),
      book.people,
      query: _search.text,
      type: _type,
      personId: _personId,
      range: _range,
    );
    final filtered =
        _search.text.isNotEmpty ||
        _type != HistoryType.all ||
        _personId != null ||
        _range != null;

    // Month headers between rows: flatten into one lazily built list.
    final month = DateFormat('MMMM yyyy');
    final items = <Object>[];
    String? current;
    for (final e in entries) {
      final label = month.format(e.date);
      if (label != current) items.add(current = label);
      items.add(e);
    }

    final scheme = Theme.of(context).colorScheme;
    final dates = DateFormat('d MMM yy');
    return Scaffold(
      appBar: AppBar(title: const Text('All transactions')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final insets = pageInsets(constraints.maxWidth, top: 0, bottom: 32);
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(insets.left, 4, insets.right, 0),
                sliver: SliverList.list(
                  children: [
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search name, note or amount',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final t in HistoryType.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(t.label),
                                selected: _type == t,
                                onSelected: (_) => setState(() => _type = t),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        InputChip(
                          avatar: const Icon(Icons.person_outline, size: 18),
                          label: Text(
                            _personId == null
                                ? 'Everyone'
                                : book.people[_personId]!.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => _pickPerson(people),
                          onDeleted: _personId == null
                              ? null
                              : () => setState(() => _personId = null),
                          deleteButtonTooltipMessage: 'Show everyone',
                        ),
                        InputChip(
                          avatar: const Icon(
                            Icons.date_range_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _range == null
                                ? 'Any date'
                                : '${dates.format(_range!.start)} – ${dates.format(_range!.end)}',
                          ),
                          onPressed: _pickRange,
                          onDeleted: _range == null
                              ? null
                              : () => setState(() => _range = null),
                          deleteButtonTooltipMessage: 'Any date',
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          '${entries.length} transaction${entries.length == 1 ? '' : 's'}',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (entries.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: filtered
                      ? EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No matching transactions',
                          message: 'Try another search or clear the filters.',
                          action: TextButton(
                            onPressed: () => setState(() {
                              _search.clear();
                              _type = HistoryType.all;
                              _personId = null;
                              _range = null;
                            }),
                            child: const Text('Clear filters'),
                          ),
                        )
                      : const EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'No transactions yet',
                          message:
                              'Lending, borrowing and repayments show up here.',
                        ),
                )
              else
                SliverPadding(
                  padding: insets,
                  sliver: SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[i];
                      if (item is String) {
                        return SectionHeader(item);
                      }
                      final e = item as LedgerEntry;
                      final first = i == 0 || items[i - 1] is String;
                      final last =
                          i == items.length - 1 || items[i + 1] is String;
                      return GroupedRow(
                        first: first,
                        last: last,
                        child: DebtTile(
                          entry: e,
                          personName: book.people[e.personId]?.name,
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

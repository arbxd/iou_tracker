import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/theme.dart';
import '../../models/expense_split.dart';
import '../../models/ledger.dart';
import '../../models/person.dart';
import '../../services/ledger_controller.dart';
import '../../utils/money_format.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/ui_kit.dart';

class SplitExpenseScreen extends StatefulWidget {
  const SplitExpenseScreen({super.key});

  @override
  State<SplitExpenseScreen> createState() => _SplitExpenseScreenState();
}

class _SplitExpenseScreenState extends State<SplitExpenseScreen> {
  /// More people than this and the list gets a search field.
  static const _searchFrom = 8;

  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  final _search = TextEditingController();
  final Set<String> _selectedIds = {};
  bool _isLoading = false;
  bool _equalSplit = true;
  bool _includeMe = false;

  /// Who leftover paise start with. Picked once, so the shares on screen are
  /// the ones that are saved.
  final _firstExtra = Random().nextInt(1 << 20);
  final Map<String, TextEditingController> _customAmounts = {};

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    _search.dispose();
    for (final c in _customAmounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  ExpenseSplit get _split {
    if (_equalSplit) {
      return ExpenseSplit.equal(
        _amountController.text,
        _selectedIds,
        includeMe: _includeMe,
        firstExtra: _firstExtra,
      );
    }
    return ExpenseSplit.custom(_amountController.text, {
      if (_includeMe)
        ExpenseSplit.me: _customAmounts[ExpenseSplit.me]?.text ?? '',
      for (final personId in _selectedIds)
        personId: _customAmounts[personId]?.text ?? '',
    });
  }

  /// Why the split cannot be saved yet, or null when it can.
  String? _problem(ExpenseSplit split) {
    if (_descController.text.trim().isEmpty) return 'Add what it was for';
    try {
      split.validate();
      return null;
    } on FormatException catch (e) {
      return e.message;
    }
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    final split = _split;
    final problem = _problem(split);
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    setState(() => _isLoading = true);
    try {
      await LedgerScope.read(context)
          .splitExpense(_descController.text.trim(), split);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Split ${formatMoney(split.totalPaise)} between '
            '${split.sharesInPaise.length} people',
          ),
        ),
      );
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toggle(String id) => setState(() {
    if (id == ExpenseSplit.me) {
      _includeMe = !_includeMe;
      if (!_includeMe) _customAmounts.remove(id)?.dispose();
    } else if (!_selectedIds.remove(id)) {
      _selectedIds.add(id);
    } else {
      _customAmounts.remove(id)?.dispose();
    }
  });

  @override
  Widget build(BuildContext context) {
    final split = _split;
    final scheme = Theme.of(context).colorScheme;
    final everyone = LedgerScope.of(context).book.people.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final q = _search.text.trim().toLowerCase();
    // Selected people stay visible while searching.
    final people = everyone
        .where(
          (p) =>
              q.isEmpty ||
              _selectedIds.contains(p.id) ||
              p.name.toLowerCase().contains(q),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Split expense')),
      bottomNavigationBar: everyone.isEmpty
          ? null
          : _SummaryBar(
              split: split,
              equal: _equalSplit,
              problem: _problem(split),
              loading: _isLoading,
              onSubmit: _submit,
            ),
      body: PageList(
        top: 4,
        bottom: 24,
        children: [
          const _Label('What was it for?'),
          TextField(
            controller: _descController,
            maxLength:
                LedgerEntry.maxNoteLength -
                LedgerController.splitNotePrefix.length,
            buildCounter: counterNearLimit,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'e.g. Dinner, trip, party',
              prefixIcon: Icon(Icons.receipt_long_outlined),
            ),
          ),
          const SizedBox(height: 16),
          const _Label('Total amount'),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              fontFeatures: Ui.tabular,
            ),
            decoration: const InputDecoration(
              hintText: '0',
              prefixIcon: Padding(
                padding: EdgeInsets.only(left: 16, right: 8),
                child: Text(
                  '₹',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                ),
              ),
              prefixIconConstraints: BoxConstraints(minWidth: 0),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Split',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('Equally')),
                  ButtonSegment(value: false, label: Text('Custom')),
                ],
                selected: {_equalSplit},
                onSelectionChanged: (v) =>
                    setState(() => _equalSplit = v.first),
              ),
            ],
          ),
          SectionHeader(
            'Who is sharing? (${split.sharesInPaise.length} selected)',
          ),
          if (everyone.isEmpty)
            const EmptyState(
              icon: Icons.people_outline_rounded,
              title: 'No people yet',
              message: 'Add people from the People tab, then split with them.',
            )
          else ...[
            if (everyone.length > _searchFrom) ...[
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search people',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _shareRow(
                    id: ExpenseSplit.me,
                    selected: _includeMe,
                    split: split,
                    avatar: const PersonAvatar(
                      initials: 'Me',
                      colorIndex: 0,
                      size: 40,
                    ),
                    name: 'Me',
                    subtitle: 'Include your own share',
                  ),
                  for (final person in people) ...[
                    const Divider(indent: 68),
                    _shareRow(
                      id: person.id,
                      selected: _selectedIds.contains(person.id),
                      split: split,
                      avatar: PersonAvatar(
                        initials: person.initials,
                        colorIndex: person.avatarColorIndex,
                        size: 40,
                      ),
                      name: person.name,
                      subtitle: _duplicateHint(person, everyone),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// People sharing a name are told apart by phone number.
  static String? _duplicateHint(Person p, List<Person> everyone) {
    final name = p.name.trim().toLowerCase();
    final same = everyone.where((o) => o.name.trim().toLowerCase() == name);
    return same.length > 1 ? (p.phone ?? 'No phone number') : null;
  }

  Widget _shareRow({
    required String id,
    required bool selected,
    required ExpenseSplit split,
    required Widget avatar,
    required String name,
    String? subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final share = split.sharesInPaise[id];
    return Semantics(
      checked: selected,
      child: InkWell(
        onTap: () => _toggle(id),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: LayoutBuilder(
              builder: (context, row) => Row(
                children: [
                  avatar,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (selected &&
                      _equalSplit &&
                      split.totalPaise > 0 &&
                      share != null)
                    RowAmount(
                      rowWidth: row.maxWidth,
                      fraction: 0.35,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          formatMoney(share),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                            fontFeatures: Ui.tabular,
                          ),
                        ),
                      ),
                    ),
                  if (selected && !_equalSplit)
                    SizedBox(
                      width: (row.maxWidth * 0.35).clamp(80, 120),
                      child: TextField(
                        controller: _customAmounts.putIfAbsent(
                          id,
                          TextEditingController.new,
                        ),
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: Ui.tabular,
                        ),
                        decoration: InputDecoration(
                          hintText: '0',
                          prefixText: '₹ ',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          semanticCounterText: 'Share for $name',
                        ),
                      ),
                    ),
                  ExcludeSemantics(
                    child: Checkbox(
                      value: selected,
                      onChanged: (_) => _toggle(id),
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

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// Pinned under the form: the live split, what is left to assign, why it
/// cannot be saved yet, and the button.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({
    required this.split,
    required this.equal,
    required this.problem,
    required this.loading,
    required this.onSubmit,
  });
  final ExpenseSplit split;
  final bool equal;
  final String? problem;
  final bool loading;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final left = split.totalPaise - split.allocatedPaise;
    final others = split.owedShares.values.fold(0, (a, b) => a + b);
    final ready = split.totalPaise > 0 && split.sharesInPaise.isNotEmpty;
    // One line: the split so far, or what is left to assign.
    final (String? line, Color tone) = !ready
        ? (null, scheme.onSurfaceVariant)
        : !equal && left != 0
        ? (
            left > 0
                ? '${formatMoney(left)} left to assign'
                : '${formatMoney(-left)} more than the total',
            colors.warning,
          )
        : (
            '${formatMoney(split.totalPaise)} split between '
                '${split.sharesInPaise.length} people'
                '${split.includesMe ? ' · you pay ${formatMoney(split.myPaise)}' : ''}'
                ' · others owe you ${formatMoney(others)}',
            scheme.onSurfaceVariant,
          );
    // The blocking reason, unless the line above already says it.
    final reason = !equal && ready && left != 0 ? null : problem;

    return Material(
      color: scheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          // Sized to its content: a bare Center would fill the whole screen.
          child: Align(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Ui.maxContentWidth),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (line != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          line,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: tone,
                          ),
                        ),
                      ),
                    if (reason != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          reason,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: loading || problem != null ? null : onSubmit,
                        icon: loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.call_split_rounded),
                        label: Text(
                          split.totalPaise > 0
                              ? 'Split ${formatMoney(split.totalPaise)}'
                              : 'Split',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

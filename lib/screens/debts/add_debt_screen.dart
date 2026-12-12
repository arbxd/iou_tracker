import 'dart:math';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/theme.dart';
import '../../models/expense_split.dart';
import '../../models/ledger.dart';
import '../../models/person.dart';
import '../../services/ledger_controller.dart';
import '../../utils/money_format.dart';
import '../../widgets/debt_tile.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/person_picker.dart';
import '../../widgets/ui_kit.dart';

/// Records a loan, a borrowing or a repayment, or edits an existing entry.
class AddDebtScreen extends StatefulWidget {
  final Person? preselectedPerson;
  final LedgerEntry? entry;
  final String? editVersion;
  final bool repayment;
  final bool settle;

  const AddDebtScreen({
    super.key,
    this.preselectedPerson,
    this.entry,
    this.editVersion,
    this.repayment = false,
    this.settle = false,
  });

  @override
  State<AddDebtScreen> createState() => _AddDebtScreenState();
}

class _AddDebtScreenState extends State<AddDebtScreen> {
  static const _tags = [
    'Rent',
    'Loan',
    'Dinner',
    'Lunch',
    'Groceries',
    'Chai',
    'Movie',
    'Travel',
    'Shopping',
    'Recharge',
    'Gas',
    'Salary',
  ];

  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  final _noteFocus = FocusNode();
  Person? _selectedPerson;
  EntryKind _kind = EntryKind.lent;
  bool get _repayment => widget.entry?.kind.isRepayment ?? widget.repayment;
  bool get _personRepayment =>
      _repayment && widget.entry == null && widget.preselectedPerson != null;
  EntryKind get _firstKind => _repayment ? EntryKind.received : EntryKind.lent;
  EntryKind get _secondKind =>
      _repayment ? EntryKind.repaid : EntryKind.borrowed;
  DateTime? _dueDate;
  DateTime? _when; // null = use current date & time on save
  bool _isLoading = false;
  String? _personError;
  String? _amountError;
  late String _version;

  @override
  void initState() {
    super.initState();
    final ledger = LedgerScope.read(context);
    // A confirmation left over from the last save must not cover this form.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    });
    _version = widget.editVersion ?? ledger.snapshot!.version;
    final entry = widget.entry;
    _selectedPerson =
        ledger.book.people[widget.preselectedPerson?.id ?? entry?.personId];
    if (entry != null) {
      _kind = entry.kind;
      _amountController.text = formatPaise(entry.amountPaise, symbol: '');
      _descController.text = entry.note ?? '';
      _when = entry.date;
      _dueDate = entry.dueDate;
    } else if (_repayment && _selectedPerson != null) {
      _kind = _repaymentKindFor(_selectedPerson!);
      if (widget.settle) {
        final balance = ledger.book.balances[_selectedPerson!.id] ?? 0;
        _amountController.text = formatPaise(balance.abs(), symbol: '');
      }
    } else if (_repayment) {
      _kind = EntryKind.received;
    }
  }

  /// A new repayment defaults to the direction that reduces what is owed.
  EntryKind _repaymentKindFor(Person p) =>
      (LedgerScope.read(context).book.balances[p.id] ?? 0) >= 0
      ? EntryKind.received
      : EntryKind.repaid;

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _dueDate ?? now.add(const Duration(days: 7));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(now) ? initial : now,
      lastDate: DateTime(max(initial.year, now.year + 5), 12, 31),
      helpText: 'Due date',
    );
    if (date != null && mounted) setState(() => _dueDate = date);
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final initial = _when ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(min(initial.year, 2000)),
      lastDate: initial.isAfter(now) ? initial : now,
      helpText: 'When did it happen?',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted) return;
    // Skipping the time picker keeps the date with the current time of day.
    final t = time ?? TimeOfDay.fromDateTime(now);
    setState(() {
      _when = DateTime(date.year, date.month, date.day, t.hour, t.minute);
    });
  }

  Future<void> _choosePerson() async {
    final ledger = LedgerScope.read(context);
    final person = await pickPerson(
      context,
      expectedVersion: widget.entry != null || _repayment ? _version : null,
    );
    if (person == null || !mounted) return;
    // Adding a person in the picker saves a new ledger version.
    if (widget.entry != null || _repayment) _version = ledger.snapshot!.version;
    setState(() {
      _selectedPerson = person;
      _personError = null;
      if (_repayment && widget.entry == null) {
        _kind = _repaymentKindFor(person);
      }
    });
  }

  /// The selected person's balance after saving, or null when unknown.
  int? _balanceAfter(Ledger book) {
    final person = _selectedPerson;
    final amount = parsePaise(_amountController.text);
    if (person == null || amount <= 0) return null;
    var balance = book.balances[person.id] ?? 0;
    final old = widget.entry;
    if (old != null && old.personId == person.id) balance -= old.signedPaise;
    return balance + _kind.sign * amount;
  }

  Future<void> _submit() async {
    if (_isLoading || ModalRoute.of(context)?.isCurrent != true) return;
    final amount = parsePaise(_amountController.text);
    setState(() {
      _personError = _selectedPerson == null ? 'Choose a person' : null;
      _amountError = amount <= 0
          ? 'Enter an amount'
          : amount > maxEntryPaise
          ? 'That is more than ${formatMoney(maxEntryPaise)}'
          : null;
    });
    if (_personError != null || _amountError != null) return;

    try {
      final ledger = LedgerScope.read(context);
      final person = _selectedPerson!;
      final old = widget.entry;
      final reversals = <String>[];
      if (_repayment) {
        final changes = {person.id: _kind.sign * amount};
        if (old != null) {
          changes.update(
            old.personId,
            (v) => v - old.signedPaise,
            ifAbsent: () => -old.signedPaise,
          );
        }
        final balances = ledger.book.balances;
        for (final delta in changes.entries) {
          final before = balances[delta.key] ?? 0;
          final after = before + delta.value;
          if (before != 0 && after != 0 && before.sign != after.sign) {
            reversals.add(
              Ledger.describeBalance(
                ledger.book.people[delta.key]!.name,
                after,
              ),
            );
          }
        }
      }
      if (reversals.isNotEmpty) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Reverse the balance?'),
            content: Text(
              'This repayment is more than what is owed. '
              'After saving:\n${reversals.join('\n')}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save repayment'),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
      }
      setState(() => _isLoading = true);
      final id = old?.id ?? LedgerController.uuid.v4();
      final note = _descController.text.trim();
      final entry = LedgerEntry(
        id: id,
        personId: person.id,
        amountPaise: amount,
        kind: _kind,
        note: note.isEmpty ? null : note,
        date: _when ?? DateTime.now(),
        dueDate: _repayment ? null : _dueDate,
        splitGroupId: old?.splitGroupId,
      );
      await ledger.change((book) {
        book.entries[id] = entry;
      }, expected: old != null || _repayment ? _version : null);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      final messenger = ScaffoldMessenger.of(context);
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            old != null
                ? 'Changes saved'
                : '${_kind.label} ${formatMoney(amount)} · ${person.name}',
          ),
        ),
      );
    } catch (e) {
      // Everything entered stays in place so it can be retried.
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String get _submitLabel {
    final name = _selectedPerson?.name;
    if (widget.entry != null) return 'Save changes';
    if (_repayment) {
      return _kind == EntryKind.received
          ? '${name ?? 'They'} paid you'
          : 'You paid ${name ?? 'them'}';
    }
    return _kind == EntryKind.lent ? 'Save · they owe you' : 'Save · you owe';
  }

  @override
  Widget build(BuildContext context) {
    if (_personRepayment && _selectedPerson == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.person_off_outlined,
          title: 'Person removed',
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final book = LedgerScope.of(context).book;
    final after = _balanceAfter(book);
    final person = _selectedPerson;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.entry != null
              ? 'Edit transaction'
              : _repayment
              ? 'Record repayment'
              : 'Add debt',
        ),
      ),
      body: PageList(
        top: 4,
        bottom: 32,
        children: [
          if (!_personRepayment) ...[
            _DirectionToggle(
              first: _firstKind,
              second: _secondKind,
              selected: _kind,
              labels: _repayment
                  ? const (
                      ('They paid me', 'You receive money'),
                      ('I paid them', 'You send money'),
                    )
                  : const (
                      ('I lent', 'They owe you'),
                      ('I borrowed', 'You owe them'),
                    ),
              onChanged: (k) => setState(() => _kind = k),
            ),
            const SizedBox(height: 16),
            const _FieldLabel('Person'),
            _PersonField(
              person: person,
              error: _personError,
              balance: person == null ? null : book.balances[person.id],
              onTap: _choosePerson,
            ),
            const SizedBox(height: 16),
          ] else ...[
            Row(
              children: [
                PersonAvatar(
                  initials: person!.initials,
                  colorIndex: person.avatarColorIndex,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _kind == EntryKind.received
                            ? 'Repayment from ${person.name}'
                            : 'Repayment to ${person.name}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        Ledger.describeBalance(
                          person.name,
                          book.balances[person.id] ?? 0,
                        ),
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
            const SizedBox(height: 16),
          ],
          const _FieldLabel('Amount'),
          TextField(
            controller: _amountController,
            autofocus: widget.entry == null && person != null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _noteFocus.requestFocus(),
            onChanged: (_) => setState(() => _amountError = null),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              fontFeatures: Ui.tabular,
            ),
            decoration: InputDecoration(
              hintText: '0',
              errorText: _amountError,
              prefixIcon: const Padding(
                padding: EdgeInsets.only(left: 16, right: 8),
                child: Text(
                  '₹',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                ),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 0),
            ),
          ),
          if (after != null && person != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'After this: ${Ledger.describeBalance(person.name, after)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.appColors.forBalance(after, scheme),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          const _FieldLabel('Note (optional)'),
          TextField(
            controller: _descController,
            focusNode: _noteFocus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'e.g. Lunch, cab, movie tickets',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
          ),
          if (!_repayment) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tag in _tags)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(tag),
                        visualDensity: VisualDensity.compact,
                        selected:
                            _descController.text.trim().toLowerCase() ==
                            tag.toLowerCase(),
                        onSelected: (_) => setState(() {
                          _descController.text = tag;
                          _descController.selection = TextSelection.collapsed(
                            offset: tag.length,
                          );
                        }),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          TileGroup(
            children: [
              _OptionRow(
                icon: Icons.schedule_rounded,
                label: 'When',
                value: _when == null
                    ? 'Now'
                    : DateFormat('d MMM yyyy, h:mm a').format(_when!),
                onTap: _pickWhen,
                onClear: _when == null
                    ? null
                    : () => setState(() => _when = null),
                clearLabel: 'Use the current time',
              ),
              if (!_repayment)
                _OptionRow(
                  icon: Icons.event_outlined,
                  label: 'Due date',
                  value: _dueDate == null
                      ? 'None'
                      : DateFormat('d MMM yyyy').format(_dueDate!),
                  onTap: _pickDate,
                  onClear: _dueDate == null
                      ? null
                      : () => setState(() => _dueDate = null),
                  clearLabel: 'Remove due date',
                ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isLoading ? null : _submit,
              style: FilledButton.styleFrom(minimumSize: const Size(64, 52)),
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Text(_submitLabel),
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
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

/// Two large options, each with an arrow, a label and what it means, so the
/// direction never depends on colour alone.
class _DirectionToggle extends StatelessWidget {
  const _DirectionToggle({
    required this.first,
    required this.second,
    required this.selected,
    required this.labels,
    required this.onChanged,
  });
  final EntryKind first;
  final EntryKind second;
  final EntryKind selected;
  final ((String, String), (String, String)) labels;
  final ValueChanged<EntryKind> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget option(EntryKind kind, (String, String) text) {
      final colors = context.appColors;
      final scheme = Theme.of(context).colorScheme;
      final on = kind == selected;
      final positive = kind.sign > 0;
      final accent = positive ? colors.positive : colors.negative;
      return Expanded(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          selected: on,
          button: true,
          child: Material(
            color: on
                ? (positive ? colors.positiveSoft : colors.negativeSoft)
                : scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Ui.radius),
              side: BorderSide(
                color: on ? accent : scheme.outlineVariant,
                width: on ? 1.5 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                if (!on) HapticFeedback.selectionClick();
                onChanged(kind);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    // Lent and repayment sent move money out of your pocket.
                    Icon(
                      kind == EntryKind.lent || kind == EntryKind.repaid
                          ? Icons.north_east_rounded
                          : Icons.south_west_rounded,
                      color: on ? accent : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            text.$1,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: on ? accent : scheme.onSurface,
                            ),
                          ),
                          Text(
                            text.$2,
                            style: TextStyle(
                              fontSize: 12,
                              color: on ? accent : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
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

    return Row(
      children: [
        option(first, labels.$1),
        const SizedBox(width: 10),
        option(second, labels.$2),
      ],
    );
  }
}

class _PersonField extends StatelessWidget {
  const _PersonField({
    required this.person,
    required this.error,
    required this.balance,
    required this.onTap,
  });
  final Person? person;
  final String? error;
  final int? balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = person;
    return Semantics(
      button: true,
      label: p == null ? 'Choose a person' : 'Person: ${p.name}. Tap to change',
      onTap: onTap,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: scheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Ui.radiusSmall),
              side: error == null
                  ? BorderSide.none
                  : BorderSide(color: scheme.error, width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      if (p == null)
                        Icon(
                          Icons.person_search_outlined,
                          color: scheme.onSurfaceVariant,
                        )
                      else
                        PersonAvatar(
                          initials: p.initials,
                          colorIndex: p.avatarColorIndex,
                          size: 36,
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p?.name ?? 'Choose a person',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: p == null
                                    ? FontWeight.w400
                                    : FontWeight.w600,
                                color: p == null
                                    ? scheme.onSurfaceVariant
                                    : scheme.onSurface,
                              ),
                            ),
                            if (p != null && balance != null)
                              Text(
                                Ledger.describeBalance(p.name, balance!),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.expand_more_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Text(
                error!,
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    required this.onClear,
    required this.clearLabel,
  });
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final String clearLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      minTileHeight: 56,
      leading: Icon(icon),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 15, color: scheme.onSurface),
      ),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.55,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 2,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: onClear == null
                      ? scheme.onSurfaceVariant
                      : scheme.primary,
                ),
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: clearLabel,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: onClear,
              ),
          ],
        ),
      ),
      onTap: onTap,
    );
  }
}

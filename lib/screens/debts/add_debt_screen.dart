import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/person.dart';
import '../../models/ledger.dart';
import '../../models/expense_split.dart';
import '../../services/ledger_controller.dart';

import 'dart:math';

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
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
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
  List<Person> _people = [];
  late String _version;

  @override
  void initState() {
    super.initState();
    final ledger = LedgerScope.read(context);
    _version = widget.editVersion ?? ledger.snapshot!.version;
    _people = ledger.book.people.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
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
      final balance = ledger.book.balances[_selectedPerson!.id] ?? 0;
      _kind = balance >= 0 ? EntryKind.received : EntryKind.repaid;
      if (widget.settle) {
        _amountController.text = formatPaise(balance.abs(), symbol: '');
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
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

  Future<void> _submit() async {
    if (_isLoading || ModalRoute.of(context)?.isCurrent != true) return;
    final amount = parsePaise(_amountController.text);
    if (_selectedPerson == null) {
      _showSnack('Please select a person');
      return;
    }
    if (amount <= 0 || amount > maxEntryPaise) {
      _showSnack('Please enter a valid amount');
      return;
    }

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
            content: Text('After this change:\n${reversals.join('\n')}'),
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
        dueDate: _dueDate,
        splitGroupId: old?.splitGroupId,
      );
      await ledger.change((book) {
        book.entries[id] = entry;
      }, expected: old != null || _repayment ? _version : null);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _quickAddPerson() async {
    var name = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quick add person'),
        content: TextField(
          onChanged: (value) => name = value,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, name.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      final ledger = LedgerScope.read(context);
      try {
        final person = await ledger.addPerson(
          name: result,
          avatarColorIndex: Random().nextInt(AppTheme.avatarColorCount),
          expected: widget.entry != null || _repayment ? _version : null,
        );
        if (!mounted) return;
        _version = ledger.snapshot!.version;
        setState(() {
          _people.add(person);
          _selectedPerson = person;
        });
      } catch (e) {
        if (mounted) _showSnack('$e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_personRepayment && _selectedPerson == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Person removed')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.entry != null
              ? 'Edit transaction'
              : _repayment
              ? 'Record repayment'
              : 'Add Debt',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Lent / Borrowed toggle
            if (_personRepayment) ...[
              Text(
                _kind == EntryKind.received
                    ? 'Repayment from ${_selectedPerson!.name}'
                    : 'Repayment to ${_selectedPerson!.name}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
            ] else ...[
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).inputDecorationTheme.fillColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _kind = _firstKind),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: _kind == _firstKind
                                ? context.appColors.positive
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text(
                              _repayment ? 'They paid me' : 'I Lent',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: _kind == _firstKind
                                    ? Colors.white
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _kind = _secondKind),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: _kind == _secondKind
                                ? context.appColors.negative
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text(
                              _repayment ? 'I paid them' : 'I Borrowed',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: _kind == _secondKind
                                    ? Colors.white
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Person selector
              const Text(
                'Person',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<Person>(
                      key: ValueKey(_selectedPerson?.id),
                      initialValue: _selectedPerson,
                      decoration: const InputDecoration(
                        hintText: 'Select person',
                      ),
                      items: _people
                          .map(
                            (p) =>
                                DropdownMenuItem(value: p, child: Text(p.name)),
                          )
                          .toList(),
                      onChanged: (p) => setState(() {
                        _selectedPerson = p;
                        // A new repayment defaults to the direction that
                        // reduces what is owed.
                        if (p != null && _repayment && widget.entry == null) {
                          final balance =
                              LedgerScope.read(context).book.balances[p.id] ??
                              0;
                          _kind = balance >= 0
                              ? EntryKind.received
                              : EntryKind.repaid;
                        }
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _quickAddPerson,
                    icon: const Icon(Icons.person_add_rounded, size: 20),
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.1),
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
            if (_repayment && _selectedPerson != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Text(
                  Ledger.describeBalance(
                    _selectedPerson!.name,
                    LedgerScope.of(context)
                            .book
                            .balances[_selectedPerson!.id] ??
                        0,
                  ),
                ),
              ),
            // Amount
            const Text(
              'Amount (₹)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                hintText: '0',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: 16, top: 12),
                  child: Text(
                    '₹',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Description
            const Text(
              'What for? (optional)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _descController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'e.g. Lunch, Uber, Movie tickets...',
                prefixIcon: Icon(Icons.note_outlined),
              ),
            ),
            const SizedBox(height: 10),
            // Quick category tags
            if (!_repayment)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children:
                    [
                      'Rent',
                      'Loan',
                      'Dinner',
                      'Lunch',
                      'Salary',
                      'Gas',
                      'Groceries',
                      'Chai',
                      'Movie',
                      'Travel',
                      'Shopping',
                      'Recharge',
                    ].map((tag) {
                      final isSelected =
                          _descController.text.trim().toLowerCase() ==
                          tag.toLowerCase();
                      return ActionChip(
                        label: Text(tag),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isSelected ? Colors.white : null,
                        ),
                        backgroundColor: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.06),
                        side: BorderSide(
                          color: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.primary
                                    .withValues(alpha: 0.15),
                        ),
                        onPressed: () {
                          setState(() {
                            _descController.text = tag;
                            _descController.selection =
                                TextSelection.fromPosition(
                                  TextPosition(offset: tag.length),
                                );
                          });
                        },
                      );
                    }).toList(),
              ),
            const SizedBox(height: 20),

            // When it happened
            const Text(
              'When (optional)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: _pickWhen,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).inputDecorationTheme.fillColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.access_time_rounded, size: 20),
                    const SizedBox(width: 12),
                    Text(
                      _when != null
                          ? DateFormat('d MMM yyyy, h:mm a').format(_when!)
                          : 'Now',
                      style: const TextStyle(fontSize: 15),
                    ),
                    const Spacer(),
                    if (_when != null)
                      GestureDetector(
                        onTap: () => setState(() => _when = null),
                        child: Icon(
                          Icons.clear,
                          size: 18,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Due date
            if (!_repayment) ...[
              const Text(
                'Due date (optional)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).inputDecorationTheme.fillColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        _dueDate != null
                            ? DateFormat('d MMMM yyyy').format(_dueDate!)
                            : 'No due date',
                        style: const TextStyle(fontSize: 15),
                      ),
                      const Spacer(),
                      if (_dueDate != null)
                        GestureDetector(
                          onTap: () => setState(() => _dueDate = null),
                          child: Icon(
                            Icons.clear,
                            size: 18,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 32),

            // Submit
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kind.sign > 0
                      ? context.appColors.positive
                      : context.appColors.negative,
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.entry != null
                            ? 'Save changes'
                            : _repayment
                            ? (_kind == EntryKind.received
                                  ? '${_selectedPerson?.name ?? 'They'} paid you'
                                  : 'You paid ${_selectedPerson?.name ?? 'them'}')
                            : _kind == EntryKind.lent
                            ? 'Record — They owe me'
                            : 'Record — I owe them',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

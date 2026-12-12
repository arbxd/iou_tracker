import 'package:material_ui/material_ui.dart';

import '../../utils/money_format.dart';

import 'package:flutter/services.dart';

import '../../models/expense_split.dart';
import '../../services/ledger_controller.dart';
import '../../widgets/person_avatar.dart';

class SplitExpenseScreen extends StatefulWidget {
  const SplitExpenseScreen({super.key});

  @override
  State<SplitExpenseScreen> createState() => _SplitExpenseScreenState();
}

class _SplitExpenseScreenState extends State<SplitExpenseScreen> {
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  final Set<String> _selectedIds = {};
  bool _isLoading = false;
  bool _equalSplit = true;
  bool _includeMe = false;
  final Map<String, TextEditingController> _customAmounts = {};

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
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
      );
    }
    return ExpenseSplit.custom(_amountController.text, {
      if (_includeMe)
        ExpenseSplit.me: _customAmounts[ExpenseSplit.me]?.text ?? '',
      for (final personId in _selectedIds)
        personId: _customAmounts[personId]?.text ?? '',
    });
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (_descController.text.trim().isEmpty) {
      _showSnack('Please add a description');
      return;
    }
    setState(() => _isLoading = true);

    try {
      await LedgerScope.read(context)
          .splitExpense(_descController.text.trim(), _split);

      if (mounted) {
        Navigator.pop(context, true);
      }
    } on FormatException catch (error) {
      if (mounted) _showSnack(error.message);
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

  @override
  Widget build(BuildContext context) {
    final split = _split;
    final people = LedgerScope.of(context).book.people.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Split Expense')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // Description
          const Text(
            'What was the expense?',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _descController,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'e.g. Dinner, Trip, Party...',
              prefixIcon: Icon(Icons.receipt_outlined),
            ),
          ),
          const SizedBox(height: 20),

          // Total amount
          const Text(
            'Total Amount (₹)',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 24),

          // Split type toggle
          Row(
            children: [
              const Text(
                'Split type',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Equal')),
                  ButtonSegment(value: false, label: Text('Custom')),
                ],
                selected: {_equalSplit},
                onSelectionChanged: (v) =>
                    setState(() => _equalSplit = v.first),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: Theme.of(context).colorScheme.primary
                      .withValues(alpha: 0.1),
                  selectedForegroundColor: Theme.of(context)
                      .colorScheme
                      .primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // People selector
          const Text(
            'Who is sharing this?',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),

          if (people.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Theme.of(context).colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.15),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.people_outline,
                    size: 40,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Add people first from the People tab',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else ...[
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
              subtitle: 'My share is covered by me',
              onTap: () => setState(() {
                _includeMe = !_includeMe;
                if (!_includeMe) {
                  _customAmounts.remove(ExpenseSplit.me)?.dispose();
                }
              }),
            ),
            for (final person in people)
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
                onTap: () => setState(() {
                  if (!_selectedIds.remove(person.id)) {
                    _selectedIds.add(person.id);
                  } else {
                    _customAmounts.remove(person.id)?.dispose();
                  }
                }),
              ),
          ],

          if (split.sharesInPaise.length >= 2 && split.totalPaise > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondary
                    .withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.secondary
                      .withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 18,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _equalSplit
                          ? '${formatMoney(split.totalPaise)} split between '
                                '${split.sharesInPaise.length} people'
                                '${split.includesMe ? ' · you pay ${formatMoney(split.myPaise)}' : ''}'
                          : 'Assigned ${formatMoney(split.allocatedPaise)} of ${formatMoney(split.totalPaise)}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Theme.of(context).colorScheme.secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 28),

          // Submit
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _submit,
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.call_split_rounded),
              label: Text(_isLoading ? 'Splitting...' : 'Split Expense'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.secondary,
              ),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _shareRow({
    required String id,
    required bool selected,
    required ExpenseSplit split,
    required Widget avatar,
    required String name,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final share = split.sharesInPaise[id];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.06)
                : Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)
                  : Theme.of(context).colorScheme.onSurfaceVariant
                        .withValues(alpha: 0.15),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected &&
                  _equalSplit &&
                  split.totalPaise > 0 &&
                  share != null)
                Text(
                  formatMoney(share),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              if (selected && !_equalSplit)
                SizedBox(
                  width: 100,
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
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: const InputDecoration(
                      hintText: '₹0',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.4),
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

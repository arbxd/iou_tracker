import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../config/theme.dart';
import '../../models/person.dart';
import '../../services/supabase_service.dart';
import '../../widgets/person_avatar.dart';

class SplitExpenseScreen extends StatefulWidget {
  const SplitExpenseScreen({super.key});

  @override
  State<SplitExpenseScreen> createState() => _SplitExpenseScreenState();
}

class _SplitExpenseScreenState extends State<SplitExpenseScreen> {
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  List<Person> _people = [];
  Set<String> _selectedIds = {};
  bool _isLoading = false;
  bool _loadingPeople = true;
  bool _equalSplit = true;
  Map<String, TextEditingController> _customAmounts = {};

  @override
  void initState() {
    super.initState();
    _loadPeople();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    for (final c in _customAmounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPeople() async {
    final people = await SupabaseService.getPeople();
    if (mounted) {
      setState(() {
        _people = people;
        _loadingPeople = false;
      });
    }
  }

  double get _totalAmount =>
      double.tryParse(_amountController.text.trim()) ?? 0;

  double get _perPersonAmount {
    if (_selectedIds.isEmpty) return 0;
    return _totalAmount / _selectedIds.length;
  }

  Future<void> _submit() async {
    if (_descController.text.trim().isEmpty) {
      _showSnack('Please add a description');
      return;
    }
    if (_totalAmount <= 0) {
      _showSnack('Please enter a valid amount');
      return;
    }
    if (_selectedIds.length < 2) {
      _showSnack('Select at least 2 people to split');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final shares = <String, double>{};
      if (_equalSplit) {
        for (final id in _selectedIds) {
          shares[id] = _perPersonAmount;
        }
      } else {
        for (final id in _selectedIds) {
          final c = _customAmounts[id];
          shares[id] = double.tryParse(c?.text ?? '0') ?? 0;
        }
      }

      await SupabaseService.createSplitExpense(
        description: _descController.text.trim(),
        totalAmount: _totalAmount,
        personIds: _selectedIds.toList(),
        shares: shares,
      );

      if (mounted) {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Split Expense')),
      body: _loadingPeople
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                // Description
                Text(
                  'What was the expense?',
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w600),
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
                Text(
                  'Total Amount (₹)',
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}')),
                  ],
                  style: GoogleFonts.inter(
                      fontSize: 28, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    hintText: '0',
                    prefixIcon: Padding(
                      padding: EdgeInsets.only(left: 16, top: 12),
                      child: Text('₹',
                          style: TextStyle(
                              fontSize: 28, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 24),

                // Split type toggle
                Row(
                  children: [
                    Text(
                      'Split type',
                      style: GoogleFonts.inter(
                          fontSize: 14, fontWeight: FontWeight.w600),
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
                        selectedBackgroundColor:
                            AppTheme.primary.withValues(alpha: 0.1),
                        selectedForegroundColor: AppTheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // People selector
                Text(
                  'Select people to split with',
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),

                if (_people.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: Colors.grey.withValues(alpha: 0.15)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.people_outline,
                            size: 40, color: Colors.grey),
                        const SizedBox(height: 8),
                        Text(
                          'Add people first from the People tab',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            color: Colors.grey,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  ..._people.map((person) {
                    final selected = _selectedIds.contains(person.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            if (selected) {
                              _selectedIds.remove(person.id);
                              _customAmounts.remove(person.id)?.dispose();
                            } else {
                              _selectedIds.add(person.id);
                              if (!_equalSplit) {
                                _customAmounts[person.id] =
                                    TextEditingController();
                              }
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppTheme.primary.withValues(alpha: 0.06)
                                : Theme.of(context).cardColor,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? AppTheme.primary.withValues(alpha: 0.4)
                                  : Colors.grey.withValues(alpha: 0.15),
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              PersonAvatar(
                                initials: person.initials,
                                colorIndex: person.avatarColorIndex,
                                size: 40,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  person.name,
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (selected && _equalSplit && _totalAmount > 0)
                                Text(
                                  '₹${_perPersonAmount.toStringAsFixed(2)}',
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.primary,
                                  ),
                                ),
                              if (selected && !_equalSplit) ...[
                                SizedBox(
                                  width: 100,
                                  child: TextField(
                                    controller: _customAmounts.putIfAbsent(
                                      person.id,
                                      () => TextEditingController(),
                                    ),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                          RegExp(r'^\d*\.?\d{0,2}')),
                                    ],
                                    style: GoogleFonts.inter(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600),
                                    decoration: const InputDecoration(
                                      hintText: '₹0',
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 8),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 8),
                              Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                                color: selected
                                    ? AppTheme.primary
                                    : Colors.grey.withValues(alpha: 0.4),
                                size: 24,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),

                if (_selectedIds.isNotEmpty && _equalSplit) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppTheme.accent.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline,
                            size: 18, color: AppTheme.accent),
                        const SizedBox(width: 8),
                        Text(
                          '${_selectedIds.length} people × ₹${_perPersonAmount.toStringAsFixed(2)} each',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.accent,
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
                      backgroundColor: AppTheme.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
    );
  }
}

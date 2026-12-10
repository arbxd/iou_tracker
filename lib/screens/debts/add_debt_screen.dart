import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/person.dart';
import '../../models/debt.dart';
import '../../services/supabase_service.dart';
import 'dart:math';

class AddDebtScreen extends StatefulWidget {
  final Person? preselectedPerson;

  const AddDebtScreen({super.key, this.preselectedPerson});

  @override
  State<AddDebtScreen> createState() => _AddDebtScreenState();
}

class _AddDebtScreenState extends State<AddDebtScreen> {
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  Person? _selectedPerson;
  DebtType _type = DebtType.lent;
  DateTime? _dueDate;
  DateTime? _when; // null = use current date & time on save
  bool _isLoading = false;
  List<Person> _people = [];
  bool _loadingPeople = true;

  @override
  void initState() {
    super.initState();
    _selectedPerson = widget.preselectedPerson;
    _loadPeople();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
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

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (date != null) setState(() => _dueDate = date);
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final initial = _when ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: now,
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
    final amount = double.tryParse(_amountController.text.trim());
    if (_selectedPerson == null) {
      _showSnack('Please select a person');
      return;
    }
    if (amount == null || amount <= 0) {
      _showSnack('Please enter a valid amount');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await SupabaseService.addDebt(
        personId: _selectedPerson!.id,
        amount: amount,
        type: _type,
        description: _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
        dueDate: _dueDate,
        createdAt: _when ?? DateTime.now(),
      );
      if (mounted) Navigator.pop(context, true);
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
    final nameController = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quick add person'),
        content: TextField(
          controller: nameController,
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
            onPressed: () => Navigator.pop(ctx, nameController.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      final person = await SupabaseService.addPerson(
        name: result,
        avatarColorIndex: Random().nextInt(AppTheme.avatarColors.length),
      );
      setState(() {
        _people.add(person);
        _selectedPerson = person;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Debt')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Lent / Borrowed toggle
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).inputDecorationTheme.fillColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _type = DebtType.lent),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: _type == DebtType.lent
                              ? AppTheme.owedGreen
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            'I Lent',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: _type == DebtType.lent
                                  ? Colors.white
                                  : Colors.grey,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _type = DebtType.borrowed),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: _type == DebtType.borrowed
                              ? AppTheme.oweRed
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            'I Borrowed',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: _type == DebtType.borrowed
                                  ? Colors.white
                                  : Colors.grey,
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
            Text(
              'Person',
              style:
                  GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (_loadingPeople)
              const LinearProgressIndicator()
            else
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
                          .map((p) => DropdownMenuItem(
                                value: p,
                                child: Text(p.name),
                              ))
                          .toList(),
                      onChanged: (p) =>
                          setState(() => _selectedPerson = p),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _quickAddPerson,
                    icon: const Icon(Icons.person_add_rounded, size: 20),
                    style: IconButton.styleFrom(
                      backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                      foregroundColor: AppTheme.primary,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 20),

            // Amount
            Text(
              'Amount (₹)',
              style:
                  GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              style: GoogleFonts.inter(
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                hintText: '0',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: 16, top: 12),
                  child: Text('₹',
                      style:
                          TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Description
            Text(
              'What for? (optional)',
              style:
                  GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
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
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                'Rent', 'Loan', 'Dinner', 'Lunch', 'Salary', 'Gas',
                'Groceries', 'Chai', 'Movie', 'Travel', 'Shopping', 'Recharge',
              ].map((tag) {
                final isSelected = _descController.text.trim().toLowerCase() ==
                    tag.toLowerCase();
                return ActionChip(
                  label: Text(tag),
                  labelStyle: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isSelected ? Colors.white : null,
                  ),
                  backgroundColor: isSelected
                      ? AppTheme.primary
                      : AppTheme.primary.withValues(alpha: 0.06),
                  side: BorderSide(
                    color: isSelected
                        ? AppTheme.primary
                        : AppTheme.primary.withValues(alpha: 0.15),
                  ),
                  onPressed: () {
                    setState(() {
                      _descController.text = tag;
                      _descController.selection = TextSelection.fromPosition(
                        TextPosition(offset: tag.length),
                      );
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // When it happened
            Text(
              'When (optional)',
              style:
                  GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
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
                      style: GoogleFonts.inter(fontSize: 15),
                    ),
                    const Spacer(),
                    if (_when != null)
                      GestureDetector(
                        onTap: () => setState(() => _when = null),
                        child: const Icon(Icons.clear, size: 18,
                            color: Colors.grey),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Due date
            Text(
              'Due date (optional)',
              style:
                  GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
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
                      style: GoogleFonts.inter(fontSize: 15),
                    ),
                    const Spacer(),
                    if (_dueDate != null)
                      GestureDetector(
                        onTap: () => setState(() => _dueDate = null),
                        child: const Icon(Icons.clear, size: 18,
                            color: Colors.grey),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Submit
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      _type == DebtType.lent ? AppTheme.owedGreen : AppTheme.oweRed,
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
                        _type == DebtType.lent
                            ? 'Record — They owe me'
                            : 'Record — I owe them',
                        style: GoogleFonts.inter(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

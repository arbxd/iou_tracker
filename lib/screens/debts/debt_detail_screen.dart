import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/debt.dart';
import '../../models/person.dart';
import '../../models/payment.dart';
import '../../services/supabase_service.dart';
import '../../widgets/person_avatar.dart';

class DebtDetailScreen extends StatefulWidget {
  final Debt debt;
  final Person? person;

  const DebtDetailScreen({super.key, required this.debt, this.person});

  @override
  State<DebtDetailScreen> createState() => _DebtDetailScreenState();
}

class _DebtDetailScreenState extends State<DebtDetailScreen> {
  late Debt _debt;
  List<Payment> _payments = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _debt = widget.debt;
    _loadPayments();
  }

  Future<void> _loadPayments() async {
    try {
      final payments = await SupabaseService.getPayments(_debt.id);
      // Reload debt to get updated amount_paid
      final debts = await SupabaseService.getDebts(personId: _debt.personId);
      final updated = debts.where((d) => d.id == _debt.id).firstOrNull;

      if (mounted) {
        setState(() {
          _payments = payments;
          if (updated != null) _debt = updated;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addPayment() async {
    final amountController = TextEditingController();
    final noteController = TextEditingController();

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
              24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Record Payment',
                style:
                    GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Remaining: ₹${_debt.remaining.toStringAsFixed(2)}',
                style: GoogleFonts.inter(fontSize: 14, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: amountController,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                      RegExp(r'^\d*\.?\d{0,2}')),
                ],
                decoration: const InputDecoration(
                  hintText: 'Amount',
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(left: 16, top: 12),
                    child: Text('₹',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w600)),
                  ),
                ),
                style: GoogleFonts.inter(
                    fontSize: 22, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(
                  hintText: 'Note (optional)',
                  prefixIcon: Icon(Icons.note_outlined),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    amountController.text =
                        _debt.remaining.toStringAsFixed(2);
                  },
                  child: const Text('Pay full remaining'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.owedGreen,
                  ),
                  onPressed: () {
                    final amount =
                        double.tryParse(amountController.text.trim());
                    if (amount == null || amount <= 0) return;
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Record Payment'),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (result == true) {
      final amount = double.tryParse(amountController.text.trim());
      if (amount != null && amount > 0) {
        await SupabaseService.addPayment(
          debtId: _debt.id,
          amount: amount,
          note: noteController.text.trim().isEmpty
              ? null
              : noteController.text.trim(),
        );
        _loadPayments();
      }
    }
  }

  Future<void> _markFullyPaid() async {
    await SupabaseService.markDebtPaid(_debt.id);
    _loadPayments();
  }

  @override
  Widget build(BuildContext context) {
    final isLent = _debt.type == DebtType.lent;
    final color = isLent ? AppTheme.owedGreen : AppTheme.oweRed;
    final isPaid = _debt.status == DebtStatus.paid;
    final progress =
        _debt.amount > 0 ? (_debt.amountPaid / _debt.amount).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Debt Details'),
        actions: [
          if (!isPaid)
            PopupMenuButton(
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'mark_paid',
                  child: Text('Mark as fully paid'),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete debt',
                      style: TextStyle(color: Colors.red)),
                ),
              ],
              onSelected: (value) async {
                if (value == 'mark_paid') {
                  await _markFullyPaid();
                } else if (value == 'delete') {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete this debt?'),
                      content: const Text('This action cannot be undone.'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: TextButton.styleFrom(
                              foregroundColor: Colors.red),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && mounted) {
                    await SupabaseService.deleteDebt(_debt.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                }
              },
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Debt card
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: color.withValues(alpha: 0.2), width: 1.5),
                  ),
                  child: Column(
                    children: [
                      if (widget.person != null) ...[
                        PersonAvatar(
                          initials: widget.person!.initials,
                          colorIndex: widget.person!.avatarColorIndex,
                          size: 56,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          widget.person!.name,
                          style: GoogleFonts.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isLent ? 'They owe you' : 'You owe them',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '₹${_debt.amount.toStringAsFixed(2)}',
                        style: GoogleFonts.inter(
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          color: color,
                          decoration: isPaid
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (_debt.description != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _debt.description!,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            color: Colors.grey,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Progress bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: Colors.grey.withValues(alpha: 0.15),
                          valueColor: AlwaysStoppedAnimation(color),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Paid: ₹${_debt.amountPaid.toStringAsFixed(2)}',
                            style: GoogleFonts.inter(
                                fontSize: 13, color: Colors.grey),
                          ),
                          Text(
                            'Remaining: ₹${_debt.remaining.toStringAsFixed(2)}',
                            style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isPaid ? Colors.grey : color),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Info row
                      Row(
                        children: [
                          _InfoChip(
                            icon: Icons.calendar_today_outlined,
                            label: DateFormat('d MMM yyyy, h:mm a')
                                .format(_debt.createdAt),
                          ),
                          if (_debt.dueDate != null) ...[
                            const SizedBox(width: 8),
                            _InfoChip(
                              icon: Icons.flag_outlined,
                              label:
                                  'Due ${DateFormat('d MMM').format(_debt.dueDate!)}',
                              color: _debt.isOverdue
                                  ? AppTheme.danger
                                  : null,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                if (!isPaid) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _addPayment,
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Record Payment'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Payment history
                if (_payments.isNotEmpty) ...[
                  Text(
                    'Payment History',
                    style: GoogleFonts.inter(
                        fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  ..._payments.map((p) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: Colors.grey.withValues(alpha: 0.15)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppTheme.owedGreen.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                color: AppTheme.owedGreen,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.note ?? 'Payment',
                                    style: GoogleFonts.inter(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Text(
                                    DateFormat('d MMM yyyy, h:mm a')
                                        .format(p.createdAt),
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '₹${p.amount.toStringAsFixed(2)}',
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.owedGreen,
                              ),
                            ),
                          ],
                        ),
                      )),
                ],
              ],
            ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _InfoChip({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: c,
            ),
          ),
        ],
      ),
    );
  }
}

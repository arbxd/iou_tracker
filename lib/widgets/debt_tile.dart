import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/debt.dart';

class DebtTile extends StatelessWidget {
  final Debt debt;
  final String? personName;
  final VoidCallback? onTap;
  final VoidCallback? onMarkPaid;
  final String currencySymbol;

  const DebtTile({
    super.key,
    required this.debt,
    this.personName,
    this.onTap,
    this.onMarkPaid,
    this.currencySymbol = '₹',
  });

  @override
  Widget build(BuildContext context) {
    final isLent = debt.type == DebtType.lent;
    final color = isLent ? AppTheme.owedGreen : AppTheme.oweRed;
    final isPaid = debt.status == DebtStatus.paid;
    final dateStr = DateFormat('d MMM yyyy, h:mm a').format(debt.createdAt);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isPaid
                ? Colors.grey.withValues(alpha: 0.2)
                : color.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            // Type indicator
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (isPaid ? Colors.grey : color).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isLent
                    ? Icons.call_received_rounded
                    : Icons.call_made_rounded,
                color: isPaid ? Colors.grey : color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),

            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (personName != null) ...[
                        Flexible(
                          child: Text(
                            personName!,
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              decoration: isPaid
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: isPaid ? Colors.grey : null,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (isPaid)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'PAID',
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      if (debt.isOverdue && !isPaid)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.danger.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'OVERDUE',
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.danger,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    debt.description ?? (isLent ? 'Lent' : 'Borrowed'),
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Colors.grey,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateStr,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Colors.grey.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),

            // Amount
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isLent ? '+' : '-'}$currencySymbol${debt.amount.toStringAsFixed(0)}',
                  style: GoogleFonts.inter(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: isPaid ? Colors.grey : color,
                    decoration:
                        isPaid ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (debt.amountPaid > 0 && !isPaid)
                  Text(
                    'Paid: $currencySymbol${debt.amountPaid.toStringAsFixed(0)}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Colors.grey,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

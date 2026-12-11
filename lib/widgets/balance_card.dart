import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../config/theme.dart';
import '../models/expense_split.dart';

class BalanceCard extends StatelessWidget {
  final int owedToYouPaise;
  final int youOwePaise;
  final String currencySymbol;

  const BalanceCard({
    super.key,
    required this.owedToYouPaise,
    required this.youOwePaise,
    this.currencySymbol = '₹',
  });

  int get net => owedToYouPaise - youOwePaise;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E1E3A), const Color(0xFF2D1B69)]
              : [AppTheme.primary, AppTheme.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: isDark ? 0.2 : 0.3),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'Net Balance',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${net >= 0 ? '+' : ''}${formatPaise(net, symbol: currencySymbol)}',
            style: GoogleFonts.inter(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          Text(
            net > 0
                ? 'You are owed overall'
                : net < 0
                    ? 'You owe overall'
                    : owedToYouPaise == 0
                        ? 'All settled up!'
                        : 'Balances offset overall',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            height: 1,
            color: Colors.white.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatColumn(
                  label: 'Owed to you',
                  amount: owedToYouPaise,
                  color: AppTheme.owedGreen,
                  icon: Icons.arrow_downward_rounded,
                  currencySymbol: currencySymbol,
                ),
              ),
              Container(
                width: 1,
                height: 40,
                color: Colors.white.withValues(alpha: 0.15),
              ),
              Expanded(
                child: _StatColumn(
                  label: 'You owe',
                  amount: youOwePaise,
                  color: AppTheme.oweRed,
                  icon: Icons.arrow_upward_rounded,
                  currencySymbol: currencySymbol,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;
  final IconData icon;
  final String currencySymbol;

  const _StatColumn({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
    required this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          formatPaise(amount, symbol: currencySymbol),
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

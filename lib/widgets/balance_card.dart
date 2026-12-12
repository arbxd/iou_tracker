import 'package:material_ui/material_ui.dart';

import '../config/theme.dart';
import '../utils/money_format.dart';

/// Net balance with the two totals behind it. Direction is spelled out in
/// words and arrows, never only by colour.
class BalanceCard extends StatelessWidget {
  final int owedToYouPaise;
  final int youOwePaise;

  const BalanceCard({
    super.key,
    required this.owedToYouPaise,
    required this.youOwePaise,
  });

  int get net => owedToYouPaise - youOwePaise;

  String get _summary => net > 0
      ? 'You are owed overall'
      : net < 0
      ? 'You owe overall'
      : owedToYouPaise == 0
      ? 'All settled up'
      : 'Balances offset overall';

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Semantics(
      container: true,
      label:
          'Net balance ${formatMoney(net, signed: true)}. $_summary. '
          'Owed to you ${formatMoney(owedToYouPaise)}. '
          'You owe ${formatMoney(youOwePaise)}.',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        decoration: BoxDecoration(
          color: colors.hero,
          borderRadius: BorderRadius.circular(Ui.radius + 4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Net balance',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colors.onHeroMuted,
              ),
            ),
            const SizedBox(height: 2),
            // Very large amounts shrink rather than wrap or clip.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatMoney(net, signed: true),
                maxLines: 1,
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: colors.onHero,
                  fontFeatures: Ui.tabular,
                ),
              ),
            ),
            Text(
              _summary,
              style: TextStyle(fontSize: 13, color: colors.onHeroMuted),
            ),
            const SizedBox(height: 14),
            Divider(color: colors.onHero.withValues(alpha: 0.18)),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final owed = _Stat(
                  label: 'Owed to you',
                  amount: owedToYouPaise,
                  icon: Icons.south_west_rounded,
                );
                final owe = _Stat(
                  label: 'You owe',
                  amount: youOwePaise,
                  icon: Icons.north_east_rounded,
                );
                // Side by side needs about 300 logical px at 100% text.
                if (constraints.maxWidth / textScale >= 300) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: owed),
                      const SizedBox(width: 16),
                      Expanded(child: owe),
                    ],
                  );
                }
                return Column(
                  children: [owed, const SizedBox(height: 10), owe],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int amount;
  final IconData icon;

  const _Stat({required this.label, required this.amount, required this.icon});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: colors.onHero.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: colors.onHero),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, color: colors.onHeroMuted),
              ),
              Text(
                formatMoney(amount),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: colors.onHero,
                  fontFeatures: Ui.tabular,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

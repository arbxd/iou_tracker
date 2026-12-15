import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../config/theme.dart';
import '../models/ledger.dart';
import '../utils/money_format.dart';

enum ChartPeriod {
  m1('1M', 1),
  m3('3M', 3),
  m6('6M', 6),
  y1('1Y', 12),
  all('All', null);

  const ChartPeriod(this.label, this.months);
  final String label;
  final int? months;

  DateTime? start(DateTime now) =>
      months == null ? null : DateTime(now.year, now.month - months!, now.day);
}

/// A balance after a transaction.
typedef BalancePoint = ({DateTime date, int balance});

/// The running balance over time for one person, oldest first. With [from],
/// the series starts at [from] with the balance carried in from before it.
/// The last point repeats the final balance at [now] so the line reaches
/// today.
List<BalancePoint> balanceSeries(
  List<LedgerEntry> history,
  DateTime now, {
  DateTime? from,
}) {
  final ordered = [...history]
    ..sort((a, b) {
      final order = a.date.compareTo(b.date);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
  var running = 0;
  final points = <BalancePoint>[];
  var carried = false;
  for (final e in ordered) {
    if (from != null && e.date.isBefore(from)) {
      running = safeAdd(running, e.signedPaise);
      continue;
    }
    if (from != null && !carried) {
      points.add((date: from, balance: running));
      carried = true;
    }
    running = safeAdd(running, e.signedPaise);
    points.add((date: e.date, balance: running));
  }
  if (from != null && !carried) points.add((date: from, balance: running));
  if (points.isNotEmpty && points.last.date.isBefore(now)) {
    points.add((date: now, balance: running));
  }
  return points;
}

/// Step chart of a person's balance with period filters, a zero line and a
/// touch/hover readout.
class BalanceChart extends StatefulWidget {
  const BalanceChart({super.key, required this.history, this.now});

  /// The person's transactions, any order.
  final List<LedgerEntry> history;

  /// Fixed "today" for tests and screenshots.
  final DateTime? now;

  @override
  State<BalanceChart> createState() => _BalanceChartState();
}

class _BalanceChartState extends State<BalanceChart> {
  ChartPeriod _period = ChartPeriod.all;
  double? _touchX;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final now = widget.now ?? DateTime.now();
    final points = balanceSeries(widget.history, now, from: _period.start(now));
    final balances = points.map((p) => p.balance);
    final high = balances.fold(0, math.max);
    final low = balances.fold(0, math.min);
    final dayFormat = DateFormat('d MMM yyyy');
    final summary = points.isEmpty
        ? 'No balance history.'
        : 'Balance history, ${_period == ChartPeriod.all ? 'all time' : 'last ${_period.label}'}. '
              'From ${formatMoney(points.first.balance, signed: true)} on '
              '${dayFormat.format(points.first.date)} to '
              '${formatMoney(points.last.balance, signed: true)} now. '
              'Highest ${formatMoney(high, signed: true)}, '
              'lowest ${formatMoney(low, signed: true)}.';

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              spacing: 8,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Balance history',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in ChartPeriod.values)
                      Tooltip(
                        message: p == ChartPeriod.all
                            ? 'All time'
                            : 'Last ${p.label}',
                        child: ChoiceChip(
                          label: Text(p.label),
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          selected: _period == p,
                          onSelected: (_) => setState(() {
                            _period = p;
                            _touchX = null;
                          }),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              label: summary,
              excludeSemantics: true,
              child: SizedBox(
                height: 160,
                child: points.length < 2
                    ? Center(
                        child: Text(
                          'No changes in this period',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          void touch(Offset p) => setState(
                            () => _touchX = p.dx.toDouble().clamp(
                              0,
                              constraints.maxWidth,
                            ),
                          );
                          return MouseRegion(
                            onHover: (e) => touch(e.localPosition),
                            onExit: (_) => setState(() => _touchX = null),
                            child: GestureDetector(
                              onTapDown: (d) => touch(d.localPosition),
                              onHorizontalDragUpdate: (d) =>
                                  touch(d.localPosition),
                              onHorizontalDragEnd: (_) =>
                                  setState(() => _touchX = null),
                              child: CustomPaint(
                                size: Size(constraints.maxWidth, 160),
                                painter: _ChartPainter(
                                  points: points,
                                  high: high,
                                  low: low,
                                  touchX: _touchX,
                                  positive: colors.positive,
                                  negative: colors.negative,
                                  grid: scheme.outlineVariant,
                                  label: scheme.onSurfaceVariant,
                                  tooltipBg: scheme.inverseSurface,
                                  tooltipFg: scheme.onInverseSurface,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
            if (points.length >= 2) ...[
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        DateFormat('d MMM yy').format(points.first.date),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Today',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.points,
    required this.high,
    required this.low,
    required this.touchX,
    required this.positive,
    required this.negative,
    required this.grid,
    required this.label,
    required this.tooltipBg,
    required this.tooltipFg,
  });

  final List<BalancePoint> points;
  final int high;
  final int low;
  final double? touchX;
  final Color positive, negative, grid, label, tooltipBg, tooltipFg;

  static const _top = 18.0;
  static const _bottom = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final t0 = points.first.date.millisecondsSinceEpoch.toDouble();
    final t1 = points.last.date.millisecondsSinceEpoch.toDouble();
    final span = math.max(1.0, t1 - t0);
    final range = math.max(1, high - low).toDouble();
    final plotH = size.height - _top - _bottom;
    double x(DateTime d) => (d.millisecondsSinceEpoch - t0) / span * size.width;
    double y(int v) => _top + (high - v) / range * plotH;
    final zeroY = y(0);

    // Step path. Points less than a pixel apart skip the horizontal step,
    // so dense histories add one vertex per point instead of two.
    final path = Path()..moveTo(0, y(points.first.balance));
    var lastX = 0.0;
    var lastY = y(points.first.balance);
    for (final p in points.skip(1)) {
      final px = x(p.date);
      final py = y(p.balance);
      if (px - lastX >= 1 || identical(p, points.last)) {
        path.lineTo(px, lastY);
      }
      path.lineTo(px, py);
      lastX = px;
      lastY = py;
    }

    final area = Path.from(path)
      ..lineTo(size.width, zeroY)
      ..lineTo(0, zeroY)
      ..close();

    void paintHalf(Rect clip, Color color) {
      canvas.save();
      canvas.clipRect(clip);
      canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.14));
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    paintHalf(Rect.fromLTRB(0, 0, size.width, zeroY), positive);
    paintHalf(Rect.fromLTRB(0, zeroY, size.width, size.height), negative);

    // Zero baseline, dashed, with its label.
    final dash = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var dx = 0.0; dx < size.width; dx += 6) {
      canvas.drawLine(
        Offset(dx, zeroY),
        Offset(math.min(dx + 3, size.width), zeroY),
        dash,
      );
    }
    _text(canvas, '₹0', Offset(0, zeroY - 14), label, 10);
    if (high > 0) {
      _text(
        canvas,
        formatMoney(high, signed: true),
        const Offset(0, 0),
        positive,
        10,
      );
    }
    if (low < 0) {
      _text(
        canvas,
        formatMoney(low, signed: true),
        Offset(0, size.height - 12),
        negative,
        10,
      );
    }

    final tx = touchX;
    if (tx == null) return;
    // The balance in effect at the touched time: last point at or before it.
    final time = t0 + tx / size.width * span;
    var hit = points.first;
    for (final p in points) {
      if (p.date.millisecondsSinceEpoch > time) break;
      hit = p;
    }
    canvas.drawLine(
      Offset(tx, 0),
      Offset(tx, size.height),
      Paint()..color = label.withValues(alpha: 0.5),
    );
    canvas.drawCircle(
      Offset(tx, y(hit.balance)),
      4,
      Paint()..color = hit.balance < 0 ? negative : positive,
    );
    final readout =
        '${DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(time.round()))}  '
        '${formatMoney(hit.balance, signed: true)}';
    final painter = _layout(readout, tooltipFg, 12);
    final w = painter.width + 16;
    final left = (tx - w / 2)
        .clamp(0.0, math.max(0.0, size.width - w))
        .toDouble();
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, 0, w, painter.height + 8),
      const Radius.circular(6),
    );
    canvas.drawRRect(box, Paint()..color = tooltipBg);
    painter.paint(canvas, Offset(left + 8, 4));
  }

  TextPainter _layout(String text, Color color, double size) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w600,
        fontFamily: 'Inter',
        fontFeatures: Ui.tabular,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas canvas, String text, Offset at, Color color, double size) =>
      _layout(text, color, size).paint(canvas, at);

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.points != points ||
      old.touchX != touchX ||
      old.positive != positive ||
      old.negative != negative ||
      old.grid != grid;
}

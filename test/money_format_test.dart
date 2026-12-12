import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/expense_split.dart';
import 'package:iou_tracker/utils/money_format.dart';

void main() {
  test('Indian grouping, whole rupees without decimals', () {
    expect(formatMoney(730000), '₹7,300');
    expect(formatMoney(12500000), '₹1,25,000');
    expect(formatMoney(100000050), '₹10,00,000.50');
    expect(formatMoney(0), '₹0');
    expect(formatMoney(0, signed: true), '₹0');
    expect(formatMoney(5), '₹0.05');
    expect(formatMoney(99999), '₹999.99');
    expect(formatMoney(100000), '₹1,000');
    expect(formatMoney(1000000), '₹10,000');
  });

  test('signs', () {
    expect(formatMoney(-45025), '-₹450.25');
    expect(formatMoney(45025, signed: true), '+₹450.25');
    expect(formatMoney(-45025, signed: true), '-₹450.25');
  });

  test('the largest entry and large totals stay exact', () {
    // maxEntryPaise = ₹9,99,99,99,999.99
    expect(formatMoney(maxEntryPaise), '₹9,99,99,99,999.99');
    // Totals across many people can exceed one entry; ints stay exact.
    expect(formatMoney(maxEntryPaise * 1000 + 1), '₹99,99,99,99,99,990.01');
    expect(formatMoney(-9007199254740991), '-₹9,00,71,99,25,47,409.91');
  });

  test('display format is separate from the input format', () {
    // Prefilled amount fields keep a plain decimal that parsePaise reads.
    expect(formatPaise(12500000, symbol: ''), '125000.00');
    expect(parsePaise(formatPaise(12500050, symbol: '')), 12500050);
  });
}

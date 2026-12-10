import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/expense_split.dart';

void main() {
  final people = {'sam', 'alex', 'lee'};

  test('equal split gives leftover paise to people in selection order', () {
    final split = ExpenseSplit.equal('100', people);
    split.validate();
    expect(split.sharesInPaise, {'sam': 3334, 'alex': 3333, 'lee': 3333});
    expect(split.allocatedPaise, 10000);

    final twoExtra = ExpenseSplit.equal('100.01', people);
    twoExtra.validate();
    expect(twoExtra.sharesInPaise, {'sam': 3334, 'alex': 3334, 'lee': 3333});
  });

  test('equal split accepts one paise each and rejects zero shares', () {
    final split = ExpenseSplit.equal('.03', people);
    split.validate();
    expect(split.sharesInPaise.values, everyElement(1));
    expect(ExpenseSplit.equal('.02', people).validate, throwsFormatException);
  });

  test('a split needs a positive total and at least two people', () {
    for (final total in ['', '.', '0', '-1', '1.001']) {
      expect(ExpenseSplit.equal(total, people).validate, throwsFormatException);
    }
    expect(ExpenseSplit.equal('5', {}).validate, throwsFormatException);
    expect(ExpenseSplit.equal('5', {'sam'}).validate, throwsFormatException);
  });

  test('custom shares accept decimal amounts that add up exactly', () {
    final split = ExpenseSplit.custom('0.30', {'sam': '.1', 'alex': '0.20'});
    split.validate();
    expect(split.sharesInPaise, {'sam': 10, 'alex': 20});
    expect(formatPaise(split.allocatedPaise), '₹0.30');
  });

  test('custom shares reject underpayment, overpayment and missing shares', () {
    for (final amount in ['.19', '.21', '', '0', '-.20', 'abc']) {
      final split = ExpenseSplit.custom('.30', {'sam': '.10', 'alex': amount});
      expect(split.validate, throwsFormatException);
    }
    final missing = ExpenseSplit.custom('.30', {'sam': '.30', 'alex': ''});
    expect(missing.validate, throwsFormatException);
  });
}

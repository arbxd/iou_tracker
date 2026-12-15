import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/expense_split.dart';
import 'package:iou_tracker/utils/money_format.dart';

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

  test('including me adds my share, leftover paise go to the others', () {
    final split = ExpenseSplit.equal('100', {'sam', 'alex'}, includeMe: true);
    split.validate();
    expect(split.sharesInPaise, {
      'sam': 3334,
      'alex': 3333,
      ExpenseSplit.me: 3333,
    });
    expect(split.myPaise, 3333);
    expect(split.owedShares, {'sam': 3334, 'alex': 3333});
  });

  test('me plus one person is a valid split; me alone is not', () {
    final pair = ExpenseSplit.equal('90', {'sam'}, includeMe: true);
    pair.validate();
    expect(pair.owedShares, {'sam': 4500});
    expect(
      ExpenseSplit.equal('90', {}, includeMe: true).validate,
      throwsFormatException,
    );
    expect(
      ExpenseSplit.custom('90', {ExpenseSplit.me: '90'}).validate,
      throwsFormatException,
    );
  });

  test('custom split with my share must still add up', () {
    final split = ExpenseSplit.custom('100', {
      ExpenseSplit.me: '40',
      'sam': '60',
    });
    split.validate();
    expect(split.owedShares, {'sam': 6000});
    expect(
      ExpenseSplit.custom('100', {ExpenseSplit.me: '40', 'sam': '50'}).validate,
      throwsFormatException,
    );
  });
  test(
    'large totals split exactly and oversized individual shares are refused',
    () {
      final split = ExpenseSplit.equal('19999999999.98', {'a', 'b'});
      split.validate();
      expect(split.owedShares, {'a': maxEntryPaise, 'b': maxEntryPaise});
      expect(
        ExpenseSplit.equal('20000000000', {'a', 'b'}).validate,
        throwsFormatException,
      );
      expect(parsePaise('999999999999999999999999999.99'), 0);
      for (var size = 2; size <= 24; size++) {
        final ids = {for (var i = 0; i < size; i++) 'p$i'};
        for (var total = size; total <= 500; total++) {
          final shares = ExpenseSplit.equal(
            formatPaise(total, symbol: ''),
            ids,
          );
          expect(shares.allocatedPaise, total);
          expect(shares.owedShares.values.last, total ~/ size);
        }
      }
    },
  );

  test('leftover paise start at a given person, so everyone takes a turn', () {
    for (final includeMe in [false, true]) {
      // 2 left over: 100.01 in three, or 100.02 in four with me.
      final total = includeMe ? '100.02' : '100.01';
      final extra = {for (final id in people) id: 0};
      for (var first = 0; first < 300; first++) {
        final split = ExpenseSplit.equal(
          total,
          people,
          includeMe: includeMe,
          firstExtra: first,
        );
        split.validate();
        final base = split.totalPaise ~/ split.sharesInPaise.length;
        for (final share in split.owedShares.entries) {
          extra[share.key] = extra[share.key]! + share.value - base;
        }
        if (includeMe) expect(split.myPaise, base);
      }
      expect(extra.values, everyElement(200));
    }
  });
}

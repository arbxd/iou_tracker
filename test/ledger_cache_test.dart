import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/history/transaction_history_screen.dart';
import 'package:iou_tracker/utils/money_format.dart';

Person person(String id) => Person(
  id: id,
  userId: 'me',
  name: id,
  avatarColorIndex: 0,
  createdAt: DateTime(2026),
);

LedgerEntry entry(String id, String personId, int paise, {int day = 1}) =>
    LedgerEntry(
      id: id,
      personId: personId,
      kind: EntryKind.lent,
      amountPaise: paise,
      date: DateTime(2026, 1, day),
    );

LedgerEntry move(String id, EntryKind kind, int paise, int day) => LedgerEntry(
  id: id,
  personId: 'a',
  kind: kind,
  amountPaise: paise,
  date: DateTime(2026, 1, day),
);

void main() {
  group('unpaid loans', () {
    Map<String, int> unpaid(List<LedgerEntry> entries) => Ledger(
      people: {'a': person('a')},
      entries: {for (final e in entries) e.id: e},
    ).unpaidLoans;

    test('repayments pay off the oldest loan first', () {
      expect(
        unpaid([
          move('l1', EntryKind.lent, 500, 1),
          move('l2', EntryKind.lent, 300, 2),
          move('r', EntryKind.received, 600, 3),
        ]),
        {'l2': 200},
      );
    });

    test('a repayment before a later loan does not touch it', () {
      expect(
        unpaid([
          move('l1', EntryKind.lent, 500, 1),
          move('r', EntryKind.received, 500, 2),
          move('l2', EntryKind.lent, 300, 3),
        ]),
        {'l2': 300},
      );
    });

    test('borrowing cancels out what they owe, and the reverse', () {
      expect(
        unpaid([
          move('b', EntryKind.borrowed, 200, 1),
          move('l1', EntryKind.lent, 500, 2),
          move('l2', EntryKind.lent, 100, 3),
        ]),
        {'l1': 300, 'l2': 100},
        reason: 'the first ₹2 of the loan clears what you owed',
      );
      expect(
        unpaid([
          move('l1', EntryKind.lent, 500, 1),
          move('b', EntryKind.borrowed, 800, 2),
        ]),
        isEmpty,
      );
    });

    test('they add up to a positive balance and follow edits', () {
      final book = Ledger(
        people: {'a': person('a')},
        entries: {
          for (final e in [
            move('l1', EntryKind.lent, 500, 1),
            move('r', EntryKind.received, 100, 2),
            move('p', EntryKind.repaid, 50, 3),
            move('l2', EntryKind.lent, 70, 4),
          ])
            e.id: e,
        },
      );
      expect(book.unpaidLoans, {'l1': 400, 'l2': 70});
      expect(
        book.balances['a'],
        520,
        reason: 'a repayment you sent is not a loan',
      );
      book.entries.remove('r');
      expect(book.unpaidLoans, {'l1': 500, 'l2': 70});
    });
  });

  test('cached balances and history follow every kind of change', () {
    final book = Ledger(
      people: {'a': person('a'), 'b': person('b')},
      entries: {'1': entry('1', 'a', 100, day: 1)},
    );
    expect(book.balances, {'a': 100, 'b': 0});
    expect(book.history('b'), isEmpty);

    book.entries['2'] = entry('2', 'b', 50, day: 2);
    expect(book.balances, {'a': 100, 'b': 50}, reason: 'after add');
    expect(book.history().map((e) => e.id), ['2', '1']);
    expect(book.history('b').map((e) => e.id), ['2']);

    book.entries['1'] = entry('1', 'a', 300, day: 3);
    expect(book.balances['a'], 300, reason: 'after edit');
    expect(book.history().first.id, '1', reason: 'resorted by new date');

    book.entries.remove('2');
    expect(book.balances['b'], 0, reason: 'after delete');
    expect(book.history('b'), isEmpty);

    book.people['c'] = person('c');
    expect(book.balances['c'], 0, reason: 'new person');

    book.entries.removeWhere((_, e) => e.personId == 'a');
    expect(book.history(), isEmpty, reason: 'after removeWhere');
    book.entries.addAll({'3': entry('3', 'c', 70)});
    expect(book.balances['c'], 70, reason: 'after addAll');
  });

  test('a copy does not share caches or changes with the original', () {
    final book = Ledger(
      people: {'a': person('a')},
      entries: {'1': entry('1', 'a', 100)},
    );
    expect(book.balances['a'], 100);
    final next = book.copy()..entries['2'] = entry('2', 'a', 50);
    expect(next.balances['a'], 150);
    expect(book.balances['a'], 100);
    expect(book.history(), hasLength(1));
    expect(next.people['a'], isNot(same(book.people['a'])));
    expect(next.entries['1'], isNot(same(book.entries['1'])));
    next.entries.remove('2');
    expect(next.toJson(), book.toJson());
  });

  test('derived data is read-only', () {
    final book = Ledger(
      people: {'a': person('a')},
      entries: {'1': entry('1', 'a', 100)},
    );
    expect(() => book.history().clear(), throwsUnsupportedError);
    expect(() => book.history('a').clear(), throwsUnsupportedError);
    expect(() => book.balances['a'] = 0, throwsUnsupportedError);
  });

  test('amounts match the way people type them', () {
    expect(plainAmount(30000), '300');
    expect(plainAmount(125050), '1250.50');
    expect(plainAmount(125005), '1250.05');
    expect(plainAmount(1), '0.01');
  });

  test('balance preview and reversals for new and edited entries', () {
    final book = Ledger(
      people: {'a': person('a'), 'b': person('b')},
      entries: {'1': entry('1', 'a', 1000)},
    );
    LedgerEntry paid(String id, String who, int paise) => LedgerEntry(
      id: id,
      personId: who,
      kind: EntryKind.received,
      amountPaise: paise,
      date: DateTime(2026, 2),
    );
    expect(book.balancesAfter(next: paid('n', 'a', 400)), {'a': 600});
    expect(
      book.reversals(next: paid('n', 'a', 1000)),
      isEmpty,
      reason: 'settling exactly is not a reversal',
    );
    expect(book.reversals(next: paid('n', 'a', 1500)), ['You owe a ₹5']);
    expect(
      book.reversals(next: paid('n', 'b', 100)),
      isEmpty,
      reason: 'b was settled, nothing to reverse',
    );

    // Editing: the old amount is taken out first, also across people.
    final old = book.entries['1']!;
    expect(book.balancesAfter(previous: old, next: entry('1', 'a', 300)), {
      'a': 300,
    });
    expect(book.balancesAfter(previous: old, next: entry('1', 'b', 300)), {
      'a': 0,
      'b': 300,
    });
    expect(book.balances['a'], 1000, reason: 'preview changes nothing');
  });

  test('amount checks', () {
    expect(amountProblem(0), 'Enter an amount');
    expect(amountProblem(1), isNull);
    expect(amountProblem(maxEntryPaise), isNull);
    expect(amountProblem(maxEntryPaise + 1), startsWith('That is more than ₹'));
  });
}

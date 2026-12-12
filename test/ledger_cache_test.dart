import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/history/transaction_history_screen.dart';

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

void main() {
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
}

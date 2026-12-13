import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/statement.dart';

Person person(String id, String name) => Person(
  id: id,
  userId: 'me',
  name: name,
  avatarColorIndex: 0,
  createdAt: DateTime(2026),
);

void main() {
  final book = Ledger(
    people: {'a': person('a', 'Asha Rao'), 'b': person('b', '=HYPERLINK("x")')},
    entries: {
      '1': LedgerEntry(
        id: '1',
        personId: 'a',
        kind: EntryKind.lent,
        amountPaise: 125050,
        date: DateTime(2026, 1, 2, 9, 5),
        note: 'Dinner, "cab"',
        dueDate: DateTime(2026, 2, 1),
      ),
      '2': LedgerEntry(
        id: '2',
        personId: 'a',
        kind: EntryKind.received,
        amountPaise: 50000,
        date: DateTime(2026, 1, 5),
      ),
      '3': LedgerEntry(
        id: '3',
        personId: 'b',
        kind: EntryKind.borrowed,
        amountPaise: 7,
        date: DateTime(2026, 1, 3),
        note: '-sneaky',
      ),
    },
  );

  test('CSV statement: oldest first, running balance, escaped cells', () {
    final csv = Statement.csv(book);
    expect(csv.startsWith('\uFEFF'), isTrue, reason: 'BOM for Excel');
    final lines = csv.substring(1).trimRight().split('\r\n');
    expect(lines, [
      'Date,Person,Type,Note,Amount (INR),Effect (INR),Balance after (INR),Due date',
      '2026-01-02 09:05,Asha Rao,Lent,"Dinner, ""cab""",1250.50,1250.50,1250.50,2026-02-01',
      '2026-01-03 00:00,"\'=HYPERLINK(""x"")",Borrowed,\'-sneaky,0.07,-0.07,-0.07,',
      '2026-01-05 00:00,Asha Rao,Repayment received,,500.00,-500.00,750.50,',
    ]);
  });

  test('CSV statement for one person', () {
    final lines = Statement.csv(book, personId: 'a').trimRight().split('\r\n');
    expect(lines, hasLength(3));
    expect(lines.every((l) => !l.contains('HYPERLINK')), isTrue);
  });

  test('file names are safe', () {
    expect(
      Statement.fileName(DateTime(2026, 3, 4)),
      'IOU-Statement-2026-03-04.csv',
    );
    expect(
      Statement.fileName(DateTime(2026, 3, 4), person: book.people['b']),
      'IOU-Statement-HYPERLINK-x-2026-03-04.csv',
    );
    expect(
      Statement.fileName(
        DateTime(2026, 3, 4),
        person: person('c', '  आशा  राव '),
      ),
      'IOU-Statement-आशा-राव-2026-03-04.csv',
    );
    expect(
      Statement.fileName(DateTime(2026, 3, 4), person: person('d', '!!!')),
      'IOU-Statement-person-2026-03-04.csv',
    );
  });

  test('reminder only when they owe you, with the oldest overdue item', () {
    final text = Statement.reminder(book, 'a', DateTime(2026, 3, 1))!;
    expect(
      text,
      'Hi Asha, a quick reminder that ₹750.50 is still pending from you '
      '(as of 1 Mar 2026). "Dinner, "cab"" was due on 1 Feb. Thanks!',
    );
    expect(
      Statement.reminder(book, 'a', DateTime(2026, 1, 20)),
      isNot(contains('was due')),
      reason: 'not overdue yet',
    );
    expect(
      Statement.reminder(book, 'b', DateTime(2026, 3, 1)),
      isNull,
      reason: 'you owe them',
    );
  });
}

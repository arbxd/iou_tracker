import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/dashboard/dashboard_screen.dart';
import 'package:iou_tracker/screens/history/transaction_history_screen.dart';
import 'package:iou_tracker/widgets/balance_chart.dart';

Person _person(String id, String name) => Person(
  id: id,
  userId: 'test',
  name: name,
  avatarColorIndex: 0,
  createdAt: DateTime(2026),
);

LedgerEntry _e(
  String id,
  String person,
  EntryKind kind,
  int paise,
  DateTime date, {
  String? note,
  DateTime? due,
  String? split,
}) => LedgerEntry(
  id: id,
  personId: person,
  kind: kind,
  amountPaise: paise,
  date: date,
  note: note,
  dueDate: due,
  splitGroupId: split,
);

void main() {
  final people = {
    'r1': _person('r1', 'Rahul'),
    'r2': _person('r2', 'Rahul'),
    's': _person('s', 'Sneha'),
  };
  final book = Ledger(
    people: people,
    entries: {
      for (final e in [
        _e(
          'a',
          'r1',
          EntryKind.lent,
          50000,
          DateTime(2026, 11, 2),
          note: 'Dinner',
        ),
        _e('b', 'r2', EntryKind.borrowed, 125000, DateTime(2026, 12, 1)),
        _e('c', 'r1', EntryKind.received, 20000, DateTime(2026, 12, 5)),
        _e(
          'd',
          's',
          EntryKind.lent,
          30050,
          DateTime(2026, 12, 10),
          note: 'Split: Pizza',
          split: 'g',
        ),
      ])
        e.id: e,
    },
  );

  test('history filters by type, person, date range and search', () {
    final all = book.history();
    expect(all.map((e) => e.id), ['d', 'c', 'b', 'a']);
    List<String> ids(List<LedgerEntry> l) => l.map((e) => e.id).toList();

    expect(ids(filterHistory(all, people, type: HistoryType.lent)), ['d', 'a']);
    expect(ids(filterHistory(all, people, type: HistoryType.repayments)), [
      'c',
    ]);
    expect(ids(filterHistory(all, people, type: HistoryType.splits)), ['d']);
    // Same-name people stay separate when filtering by person.
    expect(ids(filterHistory(all, people, personId: 'r1')), ['c', 'a']);
    expect(
      ids(
        filterHistory(
          all,
          people,
          range: DateTimeRange(
            start: DateTime(2026, 12, 1),
            end: DateTime(2026, 12, 5),
          ),
        ),
      ),
      ['c', 'b'],
      reason: 'the end day is included',
    );
    expect(ids(filterHistory(all, people, query: 'rahul')), ['c', 'b', 'a']);
    expect(ids(filterHistory(all, people, query: 'pizza')), ['d']);
    expect(ids(filterHistory(all, people, query: 'repayment')), ['c']);
    // Amounts, with or without grouping and symbol.
    expect(ids(filterHistory(all, people, query: '1,250')), ['b']);
    expect(ids(filterHistory(all, people, query: '₹300.5')), ['d']);
    expect(filterHistory(all, people, query: 'nobody'), isEmpty);
  });

  test('overdue: only people who still owe, capped at the overdue loans', () {
    final now = DateTime(2026, 12, 13, 9);
    final b = Ledger(
      people: people,
      entries: {
        for (final e in [
          // Rahul 1: ₹500 due 1 Dec, ₹200 repaid: ₹300 overdue.
          _e(
            'a',
            'r1',
            EntryKind.lent,
            50000,
            DateTime(2026, 11, 2),
            due: DateTime(2026, 12, 1),
          ),
          _e('c', 'r1', EntryKind.received, 20000, DateTime(2026, 12, 5)),
          // Rahul 2: lent with a past due date but fully repaid.
          _e(
            'x',
            'r2',
            EntryKind.lent,
            1000,
            DateTime(2026, 11, 1),
            due: DateTime(2026, 11, 10),
          ),
          _e('y', 'r2', EntryKind.received, 1000, DateTime(2026, 11, 9)),
          // Sneha: due today is not overdue yet; plus a later loan.
          _e(
            'd',
            's',
            EntryKind.lent,
            30000,
            DateTime(2026, 12, 1),
            due: DateTime(2026, 12, 13),
          ),
        ])
          e.id: e,
      },
    );
    final overdue = overdueBalances(b, now);
    expect(overdue.map((o) => (o.personId, o.paise)), [('r1', 30000)]);
    expect(overdue.single.since, DateTime(2026, 12, 1));
  });

  test('balance series carries the balance into a period and ends today', () {
    final history = book.history('r1');
    final now = DateTime(2026, 12, 13);
    final all = balanceSeries(history, now);
    expect(all.map((p) => p.balance), [50000, 30000, 30000]);
    expect(all.last.date, now);

    final recent = balanceSeries(history, now, from: DateTime(2026, 12, 3));
    expect(recent.map((p) => (p.date, p.balance)), [
      (DateTime(2026, 12, 3), 50000),
      (DateTime(2026, 12, 5), 30000),
      (now, 30000),
    ]);

    // Nothing in the period: a flat line at the carried balance.
    final quiet = balanceSeries(history, now, from: DateTime(2026, 12, 12));
    expect(quiet.map((p) => p.balance), [30000, 30000]);
    expect(balanceSeries(const [], now), isEmpty);
  });
}

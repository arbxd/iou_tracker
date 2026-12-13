import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/due_reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSink implements ReminderSink {
  bool allow = true;
  List<DueReminder>? scheduled;
  int clears = 0;

  @override
  Future<bool> requestPermission() async => allow;

  @override
  Future<void> replaceAll(List<DueReminder> reminders) async =>
      scheduled = reminders;

  @override
  Future<void> clear() async {
    clears++;
    scheduled = null;
  }
}

Person _person(String id, String name) => Person(
  id: id,
  userId: 'device',
  name: name,
  avatarColorIndex: 0,
  createdAt: DateTime(2026, 1, 1),
);

LedgerEntry _entry(
  String id,
  String person,
  EntryKind kind,
  int paise, {
  DateTime? due,
  String? note,
}) => LedgerEntry(
  id: id,
  personId: person,
  kind: kind,
  amountPaise: paise,
  date: DateTime(2026, 12, 1),
  dueDate: due,
  note: note,
);

void main() {
  final now = DateTime(2026, 12, 13, 10);

  Ledger book() => Ledger()
    ..people['asha'] = _person('asha', 'Asha')
    ..people['ravi'] = _person('ravi', 'Ravi')
    ..people['meera'] = _person('meera', 'Meera')
    // Asha owes: one loan due later, one already past, one with no date.
    ..entries['a1'] = _entry(
      'a1',
      'asha',
      EntryKind.lent,
      125050,
      due: DateTime(2026, 12, 20),
      note: 'Rent share',
    )
    ..entries['a2'] = _entry(
      'a2',
      'asha',
      EntryKind.lent,
      50000,
      due: DateTime(2026, 12, 10),
    )
    ..entries['a3'] = _entry('a3', 'asha', EntryKind.lent, 1000)
    // Ravi's loan is due soonest but he has paid it back.
    ..entries['r1'] = _entry(
      'r1',
      'ravi',
      EntryKind.lent,
      20000,
      due: DateTime(2026, 12, 15),
    )
    ..entries['r2'] = _entry('r2', 'ravi', EntryKind.received, 20000)
    // Meera: due today, but 9 am has passed; and one due tomorrow.
    ..entries['m1'] = _entry(
      'm1',
      'meera',
      EntryKind.lent,
      30000,
      due: DateTime(2026, 12, 13),
    )
    ..entries['m2'] = _entry(
      'm2',
      'meera',
      EntryKind.lent,
      40000,
      due: DateTime(2026, 12, 14),
    );

  test('only future due dates of people who still owe, soonest first', () {
    final reminders = dueReminders(book(), now);
    expect(reminders.map((r) => r.at), [
      DateTime(2026, 12, 14, 9),
      DateTime(2026, 12, 20, 9),
    ]);
    expect(reminders.map((r) => r.id), [1, 2]);
    expect(reminders.first.title, 'Payment due today');
    expect(reminders.first.body, 'Meera: ₹400 lent on 1 Dec is due today.');
    expect(
      reminders.last.body,
      'Asha: ₹1,250.50 lent on 1 Dec (Rent share) is due today.',
    );
  });

  test('a partly repaid loan shows what is still unpaid', () {
    final b = Ledger()
      ..people['asha'] = _person('asha', 'Asha')
      ..entries['a1'] = _entry(
        'a1',
        'asha',
        EntryKind.lent,
        50000,
        due: DateTime(2026, 12, 20),
      )
      ..entries['r1'] = _entry('r1', 'asha', EntryKind.received, 20000);
    expect(
      dueReminders(b, now).single.body,
      'Asha: ₹300 still unpaid of ₹500 lent on 1 Dec is due today.',
    );
  });

  test('a paid-off loan has no reminder even if they owe on another', () {
    final b = Ledger()
      ..people['asha'] = _person('asha', 'Asha')
      ..entries['a1'] = _entry(
        'a1',
        'asha',
        EntryKind.lent,
        50000,
        due: DateTime(2026, 12, 20),
      )
      ..entries['r1'] = _entry('r1', 'asha', EntryKind.received, 50000)
      ..entries['a2'] = LedgerEntry(
        id: 'a2',
        personId: 'asha',
        kind: EntryKind.lent,
        amountPaise: 10000,
        date: DateTime(2026, 12, 2),
      );
    expect(dueReminders(b, now), isEmpty);
  });

  test('borrowed money never makes a reminder', () {
    final b = Ledger()
      ..people['asha'] = _person('asha', 'Asha')
      ..entries['b1'] = _entry(
        'b1',
        'asha',
        EntryKind.borrowed,
        5000,
        due: DateTime(2026, 12, 20),
      );
    expect(dueReminders(b, now), isEmpty);
  });

  test('keeps to a limit so the phone is never flooded', () {
    final b = Ledger()..people['asha'] = _person('asha', 'Asha');
    for (var i = 0; i < 100; i++) {
      b.entries['e$i'] = _entry(
        'e$i',
        'asha',
        EntryKind.lent,
        100,
        due: DateTime(2027, 1, 1).add(Duration(days: i)),
      );
    }
    final reminders = dueReminders(b, now);
    expect(reminders, hasLength(60));
    expect(reminders.first.at, DateTime(2027, 1, 1, 9));
  });

  group('setting', () {
    late _FakeSink sink;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      DueReminders.reset();
      sink = _FakeSink();
      DueReminders.sink = sink;
      DueReminders.clock = () => now;
    });
    tearDown(() {
      DueReminders.reset();
      debugDefaultTargetPlatformOverride = null;
    });

    test('stays off when notifications are not allowed', () async {
      sink.allow = false;
      expect(
        await DueReminders.enable(book()),
        contains('Notifications are off'),
      );
      expect(DueReminders.enabled.value, isFalse);
      expect(sink.scheduled, isNull);
    });

    test('schedules when on, follows changes, clears when off', () async {
      expect(await DueReminders.enable(book()), isNull);
      expect(sink.scheduled, hasLength(2));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('due_reminders'), isTrue);

      // Meera pays everything back: her reminder goes.
      final paid = book()
        ..entries['m3'] = _entry('m3', 'meera', EntryKind.received, 70000);
      await DueReminders.sync(paid);
      expect(sink.scheduled!.map((r) => r.body), [contains('Asha')]);

      await DueReminders.disable();
      expect(sink.clears, 1);
      await DueReminders.sync(book());
      expect(sink.scheduled, isNull, reason: 'nothing scheduled while off');
    });

    test('load restores the saved choice', () async {
      SharedPreferences.setMockInitialValues({'due_reminders': true});
      await DueReminders.load();
      expect(DueReminders.enabled.value, isTrue);
    });
  });
}

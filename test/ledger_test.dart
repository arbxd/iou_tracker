import 'package:flutter_test/flutter_test.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/services/legacy_ledger.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  const time = '2026-12-10T09:01:02.003+00:00';
  final people = [
    for (final name in ['Asha', 'Bo'])
      {'id': name, 'user_id': 'email', 'name': name, 'created_at': time}
  ];
  Map<String, dynamic> debt(String id, String person, String kind, int amount,
          int paid, String status) =>
      {
        'id': id,
        'user_id': 'email',
        'person_id': person,
        'type': kind,
        'amount': amount,
        'amount_paid': paid,
        'status': status,
        'created_at': time,
        'split_group_id': 'meal',
        'due_date': time
      };
  Map<String, dynamic> payment(String id, String debt, int amount) => {
        'id': id,
        'debt_id': debt,
        'amount': amount,
        'note': 'Paid in cash',
        'created_at': time
      };

  test(
      'legacy full, partial and excess repayments preserve histories and old displayed balances',
      () {
    final book = convertLegacy({
      'people': people,
      'debts': [
        debt('1', 'Asha', 'lent', 100, 100, 'paid'),
        debt('2', 'Asha', 'borrowed', 75, 25, 'partially_paid'),
        debt('3', 'Bo', 'lent', 50, 60, 'paid')
      ],
      'payments': [
        payment('1', '1', 30),
        payment('2', '2', 25),
        payment('3', '3', 60)
      ]
    }, 'email');
    expect(book.balances, {'Asha': -5000, 'Bo': 0});
    expect(book.entries['adjustment:1']!.signedPaise, -7000);
    expect(book.entries['adjustment:3']!.signedPaise, 1000);
    expect(book.entries['1']!.date.hour, 9);
    expect(book.entries['1']!.splitGroupId, 'meal');
    expect(book.entries['1']!.dueDate, isNotNull);
    final google = Ledger()..copyAccount(book, from: 'email', to: 'google');
    expect(google.balances, book.balances);
    expect(google.people['Asha']!.userId, 'google');
    expect(() => google.copyAccount(book, from: 'email', to: 'google'),
        throwsStateError);
    google.entries.remove('1');
    expect(google.entries['payment:1']!.note, 'Paid in cash');
    expect(book.entries.containsKey('1'), isTrue);
    final restored = Ledger.fromJson(google.toJson(), 'google');
    expect(restored.balances, google.balances);
    expect(restored.copiedAccounts, contains('email'));
  });

  test(
      'same-device accounts are isolated and a stale tab cannot lose newer edits',
      () async {
    final db = newDatabaseFactoryMemory().openDatabase('accounts');
    final a = LocalLedgerStore('a', database: db);
    final b = LocalLedgerStore('b', database: db);
    final otherTab = LocalLedgerStore('a', database: db);
    await a.save(
        'empty', LedgerSnapshot(Ledger(imported: {'source'}), 'first'));
    expect((await otherTab.read()).book.imported, {'source'});
    expect((await b.read()).book.imported, isEmpty);
    await expectLater(
        otherTab.save('empty', LedgerSnapshot(Ledger(), 'outdated')),
        throwsA(isA<LedgerChanged>()));
    expect((await a.read()).version, 'first');
    await (await db).close();
  });
}

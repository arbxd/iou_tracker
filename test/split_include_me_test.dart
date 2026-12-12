import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/debts/split_expense_screen.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';

class _Store implements LedgerStore {
  @override
  String get owner => 'test';
  late LedgerSnapshot state;
  @override
  Future<LedgerSnapshot> read() async => state;
  @override
  Future<void> save(String expected, LedgerSnapshot next) async {
    if (expected != state.version) throw LedgerChanged();
    state = next;
  }
}

void main() {
  testWidgets('splitting with Me included records only the others\' shares', (
    tester,
  ) async {
    Person person(String id, String name) => Person(
      id: id,
      userId: 'test',
      name: name,
      avatarColorIndex: 0,
      createdAt: DateTime(2026),
    );
    final store = _Store()
      ..state = LedgerSnapshot(
        Ledger(
          people: {'a': person('a', 'Asha'), 'b': person('b', 'Bo')},
          entries: {},
        ),
        'start',
      );
    final ledger = LedgerController(store);
    await ledger.refresh();
    await tester.binding.setSurfaceSize(const Size(500, 1400));
    await tester.pumpWidget(
      LedgerScope(
        controller: ledger,
        child: const MaterialApp(home: SplitExpenseScreen()),
      ),
    );

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Pizza');
    await tester.enterText(fields.at(1), '300');
    await tester.tap(find.text('My share is covered by me'));
    await tester.tap(find.text('Asha'));
    await tester.pump();
    // Me + Asha: each pays half.
    expect(find.text('₹150'), findsNWidgets(2));
    await tester.tap(find.text('Bo'));
    await tester.pump();
    expect(find.text('₹100'), findsNWidgets(3));
    expect(find.textContaining('you pay ₹100'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.call_split_rounded));
    await tester.pumpAndSettle();
    final entries = ledger.book.entries.values.toList();
    expect(entries.map((e) => e.personId).toSet(), {'a', 'b'});
    expect(entries.map((e) => e.amountPaise), everyElement(10000));
  });
}

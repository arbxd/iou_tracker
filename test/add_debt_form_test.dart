import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/config/theme.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/debts/add_debt_screen.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';

class _Store implements LedgerStore {
  _Store(this.state);
  @override
  String get owner => 'test';
  LedgerSnapshot state;
  int saves = 0;
  @override
  Future<LedgerSnapshot> read() async => state;
  @override
  Future<void> save(String expected, LedgerSnapshot next) async {
    saves++;
    state = next;
  }
}

void main() {
  final asha = Person(
    id: 'a',
    userId: 'test',
    name: 'Asha',
    avatarColorIndex: 0,
    createdAt: DateTime(2026),
  );

  Future<(LedgerController, _Store)> open(
    WidgetTester tester, {
    bool withPerson = true,
  }) async {
    final store = _Store(
      LedgerSnapshot(
        Ledger(
          people: {'a': asha},
          entries: {
            'l': LedgerEntry(
              id: 'l',
              personId: 'a',
              kind: EntryKind.lent,
              amountPaise: 50000,
              date: DateTime(2026),
            ),
          },
        ),
        'v',
      ),
    );
    final ledger = LedgerController(store);
    await ledger.refresh();
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    await tester.pumpWidget(
      LedgerScope(
        controller: ledger,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: AddDebtScreen(preselectedPerson: withPerson ? asha : null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (ledger, store);
  }

  testWidgets('shows the balance after saving and validates inline', (
    tester,
  ) async {
    final (ledger, store) = await open(tester);
    await tester.tap(find.text('Save · they owe you'));
    await tester.pump();
    expect(find.text('Enter an amount'), findsOneWidget);
    expect(store.saves, 0);

    await tester.enterText(find.byType(TextField).first, '250');
    await tester.pump();
    expect(find.text('Enter an amount'), findsNothing, reason: 'cleared');
    expect(find.text('After this: Asha owes you ₹750'), findsOneWidget);

    await tester.tap(find.text('I borrowed'));
    await tester.pump();
    expect(find.text('After this: Asha owes you ₹250'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '800');
    await tester.pump();
    expect(find.text('After this: You owe Asha ₹300'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), 'Train tickets');
    await tester.tap(find.text('Save · you owe'));
    await tester.pumpAndSettle();
    expect(store.saves, 1);
    final saved = ledger.book.entries.values.firstWhere((e) => e.id != 'l');
    expect(
      (saved.kind, saved.amountPaise, saved.note),
      (EntryKind.borrowed, 80000, 'Train tickets'),
    );
    expect(ledger.book.balances['a'], -30000);
  });

  testWidgets('without a person, saving asks for one and keeps the amount', (
    tester,
  ) async {
    final (_, store) = await open(tester, withPerson: false);
    await tester.enterText(find.byType(TextField).first, '120.50');
    await tester.tap(find.text('Save · they owe you'));
    await tester.pump();
    expect(find.text('Choose a person'), findsWidgets);
    expect(store.saves, 0);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '120.50',
    );
  });
}

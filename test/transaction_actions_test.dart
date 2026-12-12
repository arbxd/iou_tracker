import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/people/person_detail_screen.dart';
import 'package:iou_tracker/screens/dashboard/dashboard_screen.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/widgets/debt_tile.dart';
import 'package:iou_tracker/widgets/balance_card.dart';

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
  testWidgets(
    'record a person-level repayment, long-press to edit, then preview and delete only the loan',
    (tester) async {
      final person = Person(
        id: 'p',
        userId: 'test',
        name: 'Asha',
        avatarColorIndex: 0,
        createdAt: DateTime(2026),
      );
      final loan = LedgerEntry(
        id: 'loan',
        personId: 'p',
        kind: EntryKind.lent,
        amountPaise: 90000,
        date: DateTime(2026),
        note: 'Lunch',
      );
      final store = _Store()
        ..state = LedgerSnapshot(
          Ledger(people: {'p': person}, entries: {'loan': loan}),
          'start',
        );
      final ledger = LedgerController(store);
      await ledger.refresh();
      await tester.pumpWidget(
        LedgerScope(
          controller: ledger,
          child: MaterialApp(home: PersonDetailScreen(person: person)),
        ),
      );
      await tester.tap(find.text('Record repayment'));
      await tester.pumpAndSettle();
      final submit = find.text('Asha paid you');
      await tester.enterText(find.byType(TextField).first, '901');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Reverse the balance?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ledger.book.entries.length, 1);
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '400');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Asha owes you ₹500'), findsOneWidget);
      final repayment = find.byWidgetPredicate(
        (w) => w is DebtTile && w.entry.kind == EntryKind.received,
      );
      await tester.ensureVisible(repayment);
      await tester.longPress(repayment);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '400.00',
      );
      await tester.enterText(find.byType(TextField).first, '450.25');
      final save = find.text('Save changes');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(ledger.book.balances['p'], 44975);
      final tile = find.byWidgetPredicate(
        (w) => w is DebtTile && w.entry.id == 'loan',
      );
      await tester.ensureVisible(tile);
      await tester.longPress(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('You owe Asha ₹450.25'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ledger.book.entries.length, 2);
      // A regular tap offers the same actions in the detail menu.
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Transaction actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(ledger.book.entries.values.single.kind, EntryKind.received);
      expect(ledger.book.balances['p'], -45025);
      await tester.tap(find.textContaining('Settle up'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '450.25',
      );
      final pay = find.text('You paid Asha');
      await tester.ensureVisible(pay);
      await tester.tap(pay);
      await tester.pumpAndSettle();
      expect(ledger.book.balances['p'], 0);
      await tester.scrollUntilVisible(find.text('Settled'), -200);
      expect(find.text('Settled'), findsOneWidget);
    },
  );

  testWidgets(
    'Recent Activity can delete one split share; Dashboard totals net each person first',
    (tester) async {
      final book = Ledger();
      for (final name in ['Asha', 'Bo']) {
        book.people[name] = Person(
          id: name,
          userId: 'test',
          name: name,
          avatarColorIndex: 0,
          createdAt: DateTime(2026),
        );
        book.entries[name] = LedgerEntry(
          id: name,
          personId: name,
          kind: EntryKind.lent,
          amountPaise: 10000,
          date: DateTime(2026),
          splitGroupId: 'meal',
        );
      }
      book.entries['borrowed'] = LedgerEntry(
        id: 'borrowed',
        personId: 'Asha',
        kind: EntryKind.borrowed,
        amountPaise: 15000,
        date: DateTime(2026),
      );
      final ledger = LedgerController(
        _Store()..state = LedgerSnapshot(book, 'start'),
      );
      await ledger.refresh();
      await tester.pumpWidget(
        LedgerScope(
          controller: ledger,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      var card = tester.widget<BalanceCard>(find.byType(BalanceCard));
      expect((card.owedToYouPaise, card.youOwePaise), (10000, 5000));
      final share = find.byWidgetPredicate(
        (w) => w is DebtTile && w.entry.id == 'Asha',
      );
      await tester.scrollUntilVisible(share, 200);
      await tester.ensureVisible(share);
      await tester.pumpAndSettle();
      await tester.longPress(share);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Only this split share'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(ledger.book.entries['Bo']!.splitGroupId, 'meal');
      await tester.scrollUntilVisible(find.byType(BalanceCard), -200);
      card = tester.widget<BalanceCard>(find.byType(BalanceCard));
      expect((card.owedToYouPaise, card.youOwePaise), (10000, 15000));
    },
  );
}

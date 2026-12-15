import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/config/theme.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/debts/debt_detail_screen.dart';
import 'package:iou_tracker/screens/people/person_detail_screen.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';

class _Store implements LedgerStore {
  _Store(this.state);
  @override
  String get owner => 'me';
  LedgerSnapshot state;
  @override
  Future<LedgerSnapshot> read() async => state;
  @override
  Future<void> save(String expected, LedgerSnapshot next) async => state = next;
}

final asha = Person(
  id: 'a',
  userId: 'me',
  name: 'Asha',
  avatarColorIndex: 0,
  createdAt: DateTime(2026),
);
LedgerEntry lent(String id, int paise) => LedgerEntry(
  id: id,
  personId: 'a',
  kind: EntryKind.lent,
  amountPaise: paise,
  date: DateTime(2026, 1, 2),
  note: 'Note $id',
);

Future<LedgerController> open() async {
  final c = LedgerController(
    _Store(
      LedgerSnapshot(
        Ledger(
          people: {'a': asha},
          entries: {'1': lent('1', 500), '2': lent('2', 700)},
        ),
        'v',
      ),
    ),
  );
  await c.refresh();
  return c;
}

Widget app(LedgerController c, Widget home) => LedgerScope(
  controller: c,
  child: MaterialApp(
    theme: AppTheme.lightTheme,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => home),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('a deleted transaction comes back with Undo', (tester) async {
    final c = await open();
    await tester.pumpWidget(app(c, const DebtDetailScreen(entryId: '1')));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(c.book.entries.containsKey('1'), isFalse);
    expect(find.text('Deleted lent · ₹5 for Asha'), findsOneWidget);
    expect(find.text('open'), findsOneWidget, reason: 'details closed');

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(c.book.entries['1']?.note, 'Note 1');
    expect(c.book.balances['a'], 1200);
  });

  testWidgets('a deleted person comes back with all transactions', (
    tester,
  ) async {
    final c = await open();
    await tester.pumpWidget(app(c, PersonDetailScreen(person: asha)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete person'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You can undo this'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(c.book.people, isEmpty);
    expect(c.book.entries, isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(c.book.people['a']?.name, 'Asha');
    expect(c.book.history('a').map((e) => e.id), ['2', '1']);
  });

  test('undo keeps anything changed since the delete', () async {
    final c = await open();
    final removed = c.book.entries['1']!;
    await c.change((b) => b.entries.remove('1'));
    // The ID was reused before Undo was tapped: keep the newer record.
    await c.change((b) => b.entries['1'] = lent('1', 9900));
    expect(await c.undoDelete(entries: [removed]), 0);
    expect(c.book.entries['1']!.amountPaise, 9900);

    // A transaction whose person has gone is not restored on its own.
    final second = c.book.entries['2']!;
    await c.change(
      (b) => b
        ..entries.clear()
        ..people.clear(),
    );
    expect(await c.undoDelete(entries: [second]), 0);
    expect(c.book.entries, isEmpty);
  });

  test('an undo that would leave an invalid ledger changes nothing', () async {
    final c = await open();
    final before = c.snapshot!;
    await expectLater(
      c.undoDelete(entries: [lent('1', 100), lent('broken', 0)]),
      throwsFormatException,
    );
    expect(c.snapshot!.version, before.version);
    expect(c.book.toJson(), before.book.toJson());
  });

  testWidgets('a reminder is reviewed, edited and copied, never sent', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final c = await open();
    await tester.pumpWidget(app(c, PersonDetailScreen(person: asha)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Send a reminder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹12 is still pending'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Hi Asha, ₹12 please  ');
    await tester.tap(find.text('Copy message'));
    await tester.pumpAndSettle();
    expect(copied, 'Hi Asha, ₹12 please');
    expect(find.textContaining('Message copied'), findsOneWidget);
    expect(c.book.entries, hasLength(2), reason: 'nothing recorded');
  });
}

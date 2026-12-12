import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/people/people_list_screen.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';

class _Store implements LedgerStore {
  _Store(this.state);
  @override
  String get owner => 'test';
  LedgerSnapshot state;
  @override
  Future<LedgerSnapshot> read() async => state;
  @override
  Future<void> save(String expected, LedgerSnapshot next) async => state = next;
}

void main() {
  testWidgets('People are listed by amount, largest first, settled last', (
    tester,
  ) async {
    Person person(String id) => Person(
      id: id,
      userId: 'test',
      name: id,
      avatarColorIndex: 0,
      createdAt: DateTime(2026),
    );
    LedgerEntry entry(String id, EntryKind kind, int paise) => LedgerEntry(
      id: 'e$id',
      personId: id,
      kind: kind,
      amountPaise: paise,
      date: DateTime(2026),
    );
    final ids = ['Asha', 'Bo', 'Cy', 'Dev', 'Eli'];
    final book = Ledger(
      people: {for (final id in ids) id: person(id)},
      entries: {
        'eAsha': entry('Asha', EntryKind.lent, 5000), // owes me ₹50
        'eBo': entry('Bo', EntryKind.lent, 90000), // owes me ₹900
        'eCy': entry('Cy', EntryKind.borrowed, 30000), // I owe ₹300
        // Dev settled, Eli owes ₹50 (ties with Asha, name order)
        'eEli': entry('Eli', EntryKind.lent, 5000),
      },
    );
    final ledger = LedgerController(_Store(LedgerSnapshot(book, 'v')));
    await ledger.refresh();
    await tester.binding.setSurfaceSize(const Size(500, 1400));
    await tester.pumpWidget(
      LedgerScope(
        controller: ledger,
        child: const MaterialApp(home: PeopleListScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final order = [...ids]
      ..sort(
        (a, b) => tester
            .getTopLeft(find.text(a))
            .dy
            .compareTo(tester.getTopLeft(find.text(b)).dy),
      );
    expect(order, ['Bo', 'Cy', 'Asha', 'Eli', 'Dev']);
  });
}

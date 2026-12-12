import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/settings/import_preview_dialog.dart';
import 'package:iou_tracker/services/ledger_file.dart';

void main() {
  testWidgets(
    'review an edited transaction before accepting its file version',
    (tester) async {
      final person = Person(
        id: 'p',
        userId: 'device',
        name: 'Rahul',
        avatarColorIndex: 0,
        createdAt: DateTime(2026),
      );
      Ledger book(int amount) => Ledger(
        people: {'p': person},
        entries: {
          'e': LedgerEntry(
            id: 'e',
            personId: 'p',
            kind: EntryKind.lent,
            amountPaise: amount,
            date: DateTime(2026),
          ),
        },
      );
      final local = book(100);
      (ImportPreview, bool)? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Choose backup'),
                onPressed: () async {
                  result = await showDialog<(ImportPreview, bool)>(
                    context: context,
                    builder: (_) => ImportPreviewDialog(
                      plan: LedgerFile.parse(LedgerFile.export(book(250))),
                      original: local,
                      owner: 'device',
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose backup'));
      await tester.pumpAndSettle();
      expect(find.text('Balance after import: ₹1'), findsOneWidget);
      await tester.tap(find.text('Use file version for Rahul'));
      await tester.pumpAndSettle();
      expect(find.text('Balance after import: ₹2.50'), findsOneWidget);
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(result!.$1.updated, 1);
      expect(result!.$2, isFalse);
      expect(local.balances['p'], 100);
    },
  );
}

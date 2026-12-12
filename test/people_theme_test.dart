import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/config/theme.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/people/people_list_screen.dart';
import 'package:iou_tracker/widgets/ui_kit.dart';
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
  testWidgets(
    'People rows follow a theme change made while the tab is hidden',
    (tester) async {
      final person = Person(
        id: 'p',
        userId: 'test',
        name: 'Asha',
        avatarColorIndex: 0,
        createdAt: DateTime(2026),
      );
      final ledger = LedgerController(
        _Store(LedgerSnapshot(Ledger(people: {'p': person}), 'v')),
      );
      await ledger.refresh();
      final mode = ValueNotifier(ThemeMode.dark);
      final tab = ValueNotifier(0);
      await tester.pumpWidget(
        LedgerScope(
          controller: ledger,
          child: ValueListenableBuilder(
            valueListenable: mode,
            builder: (_, m, __) => MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: m,
              home: ValueListenableBuilder(
                valueListenable: tab,
                builder: (_, i, __) => IndexedStack(
                  index: i,
                  children: const [PeopleListScreen(), SizedBox()],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The row background, painted by the list group around the row.
      Color cardColor() =>
          (tester
                      .widget<Container>(
                        find
                            .descendant(
                              of: find.byType(GroupedRow),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color!;
      Color nameColor() => tester.widget<Text>(find.text('Asha')).style!.color!;

      expect(nameColor(), AppTheme.darkTheme.colorScheme.onSurface);
      tab.value = 1; // hide People, like opening Settings
      await tester.pumpAndSettle();
      mode.value = ThemeMode.light;
      await tester.pumpAndSettle();
      tab.value = 0;
      await tester.pumpAndSettle();
      expect(cardColor(), AppTheme.lightTheme.cardColor);
      expect(nameColor(), AppTheme.lightTheme.colorScheme.onSurface);
    },
  );
}

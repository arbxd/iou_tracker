import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/config/theme.dart';
import 'package:iou_tracker/models/expense_split.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/screens/dashboard/dashboard_screen.dart';
import 'package:iou_tracker/screens/dashboard/home_shell.dart';
import 'package:iou_tracker/screens/debts/add_debt_screen.dart';
import 'package:iou_tracker/screens/debts/debt_detail_screen.dart';
import 'package:iou_tracker/screens/debts/split_expense_screen.dart';
import 'package:iou_tracker/screens/history/transaction_history_screen.dart';
import 'package:iou_tracker/screens/people/people_list_screen.dart';
import 'package:iou_tracker/screens/people/person_detail_screen.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/widgets/balance_card.dart';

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

const _longName =
    'Venkatanarasimharajuvaripeta Subrahmanyam Lakshminarayanan Iyer';

Ledger _book() {
  Person p(String id, String name, {String? phone}) => Person(
    id: id,
    userId: 'test',
    name: name,
    phone: phone,
    avatarColorIndex: id.hashCode,
    createdAt: DateTime(2026),
  );
  final now = DateTime.now();
  return Ledger(
    people: {
      'long': p('long', _longName, phone: '+91 98765 43210'),
      'big': p('big', 'Rahul'),
      'big2': p('big2', 'Rahul'),
    },
    entries: {
      for (final e in [
        LedgerEntry(
          id: 'e1',
          personId: 'long',
          kind: EntryKind.lent,
          amountPaise: maxEntryPaise,
          note: 'A very long note about a family wedding and travel costs',
          date: now.subtract(const Duration(days: 40)),
          dueDate: now.subtract(const Duration(days: 3)),
        ),
        LedgerEntry(
          id: 'e2',
          personId: 'big',
          kind: EntryKind.borrowed,
          amountPaise: maxEntryPaise - 1,
          date: now.subtract(const Duration(days: 2)),
        ),
        LedgerEntry(
          id: 'e3',
          personId: 'big2',
          kind: EntryKind.received,
          amountPaise: 12345678,
          date: now.subtract(const Duration(days: 1)),
          splitGroupId: 'g',
        ),
      ])
        e.id: e,
    },
  );
}

void main() {
  const widths = [320.0, 360.0, 390.0, 412.0, 600.0, 768.0, 1024.0, 1280.0];
  const scales = [1.0, 1.5, 2.0];

  Future<void> pumpAt(
    WidgetTester tester,
    Widget screen,
    double width,
    double scale,
    ThemeData theme,
  ) async {
    final ledger = LedgerController(_Store(LedgerSnapshot(_book(), 'v')));
    await ledger.refresh();
    tester.view.physicalSize = Size(width, 800) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      LedgerScope(
        controller: ledger,
        child: MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: screen,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final screens = <String, Widget Function()>{
    'dashboard': () => const DashboardScreen(),
    'people': () => const PeopleListScreen(),
    'person': () => PersonDetailScreen(person: _book().people['long']!),
    'history': () => const TransactionHistoryScreen(),
    'shell': () => const HomeShell(),
    'add debt': () => const AddDebtScreen(),
    'repayment': () => AddDebtScreen(
          preselectedPerson: _book().people['long']!,
          repayment: true,
          settle: true,
        ),
    'split': () => const SplitExpenseScreen(),
    'transaction': () => const DebtDetailScreen(entryId: 'e1'),
  };

  for (final MapEntry(key: name, value: build) in screens.entries) {
    testWidgets(
      '$name lays out without overflow at every width and text size',
      (tester) async {
        for (final width in widths) {
          for (final scale in scales) {
            for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
              await pumpAt(tester, build(), width, scale, theme);
              expect(
                tester.takeException(),
                isNull,
                reason:
                    '$name at ${width}px, ${scale}x text, '
                    '${theme.brightness.name}',
              );
            }
          }
        }
      },
    );
  }

  testWidgets('balance totals stack vertically when space is short', (
    tester,
  ) async {
    Future<double> gap(double width, double scale) async {
      await pumpAt(
        tester,
        const Scaffold(
          body: BalanceCard(owedToYouPaise: 100, youOwePaise: 200),
        ),
        width,
        scale,
        AppTheme.lightTheme,
      );
      return tester.getTopLeft(find.text('You owe')).dy -
          tester.getTopLeft(find.text('Owed to you')).dy;
    }

    expect(await gap(412, 1), 0, reason: 'side by side');
    expect(await gap(320, 2), greaterThan(0), reason: 'stacked');
  });

  testWidgets('wide screens use a navigation rail', (tester) async {
    await pumpAt(tester, const HomeShell(), 1024, 1, AppTheme.lightTheme);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await pumpAt(tester, const HomeShell(), 412, 1, AppTheme.lightTheme);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}

// Entry point for store/website screenshots: fills the device ledger with demo
// data, then starts the normal app. Not part of the shipped app.
//
//   flutter build web --release -t tool/screenshot_main.dart
//   serve build/web, open /?theme=light (or dark)
//   &screen=people|settings|person|history|add|repay|split|detail opens that
//   screen directly (person/detail: Rahul and his latest transaction).
//   &empty=1 starts with an empty ledger, for empty states.
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/config/theme.dart';
import 'package:iou_tracker/screens/dashboard/home_shell.dart';
import 'package:iou_tracker/screens/debts/add_debt_screen.dart';
import 'package:iou_tracker/screens/debts/debt_detail_screen.dart';
import 'package:iou_tracker/screens/debts/split_expense_screen.dart';
import 'package:iou_tracker/screens/history/transaction_history_screen.dart';
import 'package:iou_tracker/screens/people/person_detail_screen.dart';
import 'package:iou_tracker/services/ledger_controller.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/accounts.dart';
import 'package:iou_tracker/services/device_owner.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:iou_tracker/services/theme_controller.dart';

Ledger demoLedger(DateTime now, String owner) {
  final people = <String, Person>{};
  void person(String id, String name, int colour, [String? phone]) =>
      people[id] = Person(
        id: id,
        userId: owner,
        name: name,
        phone: phone,
        avatarColorIndex: colour,
        createdAt: now.subtract(const Duration(days: 60)),
      );
  person('ananya', 'Ananya Rao', 0);
  person('arjun', 'Arjun Mehta', 1);
  person('karan', 'Karan Singh', 2);
  person('priya', 'Priya Patel', 3, '+91 91234 56780');
  person('rahul', 'Rahul Sharma', 4, '+91 98765 43210');
  person('sneha', 'Sneha Iyer', 5);

  final entries = <String, LedgerEntry>{};
  var n = 0;
  void entry(
    String who,
    EntryKind kind,
    int rupees,
    Duration ago,
    String note, {
    String? split,
  }) {
    final id = 'e${n++}';
    entries[id] = LedgerEntry(
      id: id,
      personId: who,
      kind: kind,
      amountPaise: rupees * 100,
      date: now.subtract(ago),
      note: note,
      splitGroupId: split,
    );
  }

  Duration days(int d, [int h = 0]) => Duration(days: d, hours: h);
  // Balances: Ananya +2650, Arjun +200, Karan -700, Priya +650,
  // Rahul +2550, Sneha +1950; net +7300.
  for (final who in ['rahul', 'ananya', 'sneha']) {
    entry(
      who,
      EntryKind.lent,
      450,
      Duration.zero,
      'Pizza night',
      split: 'pizza',
    );
  }
  entry('karan', EntryKind.repaid, 800, days(1, 2), 'UPI');
  entry('karan', EntryKind.borrowed, 1500, days(4, 3), 'Groceries');
  entry('ananya', EntryKind.lent, 2200, days(6), 'Movie and dinner');
  entry('arjun', EntryKind.lent, 200, days(9), 'Chai and snacks');
  // Due a week ago and still unpaid: shows under Overdue.
  entries['e${n - 1}'] = LedgerEntry(
    id: 'e${n - 1}',
    personId: 'arjun',
    kind: EntryKind.lent,
    amountPaise: 20000,
    date: now.subtract(days(9)),
    note: 'Chai and snacks',
    dueDate: now.subtract(days(7)),
  );
  entry('priya', EntryKind.lent, 650, days(12), 'Cab share');
  entry('rahul', EntryKind.borrowed, 600, days(16), 'Lunch at the office');
  entry('sneha', EntryKind.lent, 1500, days(20), 'Hostel deposit');
  entry('rahul', EntryKind.lent, 1200, days(30), 'Cab to the airport');
  entry('rahul', EntryKind.received, 1000, days(35), 'Part payment');
  entry('rahul', EntryKind.lent, 2500, days(45), 'Concert tickets');
  return Ledger(people: people, entries: entries);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.load();
  ThemeController.mode.value = switch (Uri.base.queryParameters['theme']) {
    'dark' => ThemeMode.dark,
    'light' => ThemeMode.light,
    _ => ThemeController.mode.value,
  };
  // The web ledger is encrypted; the demo data needs no real passphrase.
  const passphrase = 'screenshots';
  final vault = ledgerVault;
  if (vault != null) {
    await (vault.isSetUp ? vault.unlock(passphrase) : vault.create(passphrase));
  }
  final empty = Uri.base.queryParameters['empty'] == '1';
  final today = DateTime.now();
  final owner = await loadDeviceOwner();
  final store = LocalLedgerStore(owner, adopt: true);
  final current = await store.read();
  await store.save(
    current.version,
    // Pizza night at 8:30 PM yesterday; the rest counts back from it.
    LedgerSnapshot(
      empty
          ? Ledger()
          : demoLedger(
              DateTime(today.year, today.month, today.day - 1, 20, 30),
              owner,
            ),
      'demo-${DateTime.now().millisecondsSinceEpoch}',
    ),
  );
  await accounts.start();
  final screen = Uri.base.queryParameters['screen'];
  final book = demoLedger(DateTime.now(), owner);
  final rahul = book.people['rahul']!;
  Widget home() => switch (screen) {
    'people' => const HomeShell(initialIndex: 1),
    'settings' => const HomeShell(initialIndex: 2),
    'person' => PersonDetailScreen(person: rahul),
    'history' => const TransactionHistoryScreen(),
    'add' => const AddDebtScreen(),
    'repay' => AddDebtScreen(preselectedPerson: rahul, repayment: true),
    'split' => const SplitExpenseScreen(),
    'detail' => DebtDetailScreen(entryId: book.history('rahul').first.id),
    _ => const HomeShell(),
  };
  runApp(
    ValueListenableBuilder(
      valueListenable: ThemeController.mode,
      builder: (context, mode, _) => LedgerScope(
        controller: accounts.ledger,
        child: MaterialApp(
          title: 'IOU Tracker',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          home: Builder(
            builder: (context) => LedgerScope.of(context).snapshot == null
                ? const SizedBox()
                : home(),
          ),
        ),
      ),
    ),
  );
}

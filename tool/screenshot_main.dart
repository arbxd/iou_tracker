// Entry point for store/website screenshots: fills the device ledger with demo
// data, then starts the normal app. Not part of the shipped app.
//
//   flutter build web --release -t tool/screenshot_main.dart
//   serve build/web, open /?theme=light (or dark)
import 'package:material_ui/material_ui.dart';
import 'package:iou_tracker/app.dart';
import 'package:iou_tracker/models/ledger.dart';
import 'package:iou_tracker/models/person.dart';
import 'package:iou_tracker/services/accounts.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/local_ledger_store.dart';
import 'package:iou_tracker/services/theme_controller.dart';

Ledger demoLedger(DateTime now) {
  final people = <String, Person>{};
  void person(String id, String name, int colour) => people[id] = Person(
      id: id,
      userId: Accounts.deviceOwner,
      name: name,
      avatarColorIndex: colour,
      createdAt: now.subtract(const Duration(days: 30)));
  person('rahul', 'Rahul Sharma', 0);
  person('ananya', 'Ananya Rao', 1);
  person('sneha', 'Sneha Iyer', 2);
  person('karan', 'Karan Singh', 3);
  person('vikram', 'Vikram Nair', 4);
  person('priya', 'Priya Menon', 5);

  final entries = <String, LedgerEntry>{};
  var n = 0;
  void entry(String who, EntryKind kind, int rupees, Duration ago, String note,
      {String? split}) {
    final id = 'e${n++}';
    entries[id] = LedgerEntry(
        id: id,
        personId: who,
        kind: kind,
        amountPaise: rupees * 100,
        date: now.subtract(ago),
        note: note,
        splitGroupId: split);
  }

  const pizza = Duration.zero;
  for (final who in ['rahul', 'ananya', 'sneha']) {
    entry(who, EntryKind.lent, 450, pizza, 'Pizza night', split: 'pizza');
  }
  entry('karan', EntryKind.borrowed, 1500, const Duration(days: 1, hours: 3),
      'Groceries');
  entry('vikram', EntryKind.lent, 6000, const Duration(days: 3), 'Goa hotel');
  entry('priya', EntryKind.borrowed, 2650, const Duration(days: 5),
      'Concert tickets');
  entry('rahul', EntryKind.lent, 4000, const Duration(days: 8), 'Rent share');
  entry('ananya', EntryKind.received, 400, const Duration(days: 9), 'UPI');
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
  final today = DateTime.now();
  final store = LocalLedgerStore(Accounts.deviceOwner);
  final current = await store.read();
  await store.save(
      current.version,
      // Pizza night at 8:30 PM yesterday; the rest counts back from it.
      LedgerSnapshot(
          demoLedger(DateTime(today.year, today.month, today.day - 1, 20, 30)),
          'demo-${DateTime.now().millisecondsSinceEpoch}'));
  await accounts.start();
  runApp(const IOUTrackerApp());
}

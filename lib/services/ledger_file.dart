import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../models/ledger.dart';
import '../models/person.dart';

/// Backup files use the "Who Owes Me" backup structure (version 2), so the
/// same file works in both apps. Each event is a signed amount in paise:
/// positive means the person owes you more, negative means less.
/// Details that format cannot hold are kept in extra `iou_*` fields.
class LedgerFile {
  static const rupeeId = '25ebe63f-557e-44ad-be06-876c2c35e053';
  static const _rupee = {
    'color': -28900,
    'colorEnabled': true,
    'shortName': '₹',
    'id': rupeeId,
    'name': 'Indian Rupee',
  };
  static const _tags = [
    'Rent', 'Loan', 'Dinner', 'Salary', 'Gas', 'Bills', 'Interest', //
    'Groceries', 'Gift', 'Tickets', 'Drinks', 'Utilities', 'Parking',
    'Transport', 'Movies', 'Shopping', 'Coffee', 'Snacks', 'Favour', 'Lunch',
    'Borrow',
  ];

  static String fileName(DateTime now) =>
      'IOU-Tracker-${now.year}-${_two(now.month)}-${_two(now.day)}.txt';
  static String _two(int n) => n.toString().padLeft(2, '0');

  static String export(Ledger book) {
    final people = book.people.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return jsonEncode({
      'currency_ids': [rupeeId],
      'history': [],
      'infoTags': _tags,
      'map_currencies': {rupeeId: _rupee},
      'map_people': {
        for (final p in people)
          p.id: {
            'events': [
              for (final e in book.history(p.id).reversed)
                {
                  'isFromWidget': false,
                  'time': e.date.millisecondsSinceEpoch,
                  'cents': e.signedPaise,
                  'currencyId': rupeeId,
                  'id': e.id,
                  if (e.note != null || e.kind.isRepayment)
                    'name': e.note ?? 'Settlement',
                  'iou_kind': e.kind.name,
                  if (e.dueDate != null)
                    'iou_due_date': e.dueDate!.toIso8601String(),
                  if (e.splitGroupId != null) 'iou_split_group': e.splitGroupId,
                }
            ],
            'id': p.id,
            'name': p.name,
            'iou_color': p.avatarColorIndex,
            if (p.phone != null) 'iou_phone': p.phone,
            'iou_created': p.createdAt.toIso8601String(),
          }
      },
      'people_ids': [for (final p in people) p.id],
      'version': 2,
    });
  }

  static ImportPlan parse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw.replaceFirst('﻿', '').trim());
    } on FormatException {
      throw const ImportFormatException('This file is not valid JSON.');
    }
    if (decoded is! Map || decoded['map_people'] is! Map) {
      throw const ImportFormatException(
          'This is not an IOU Tracker or "Who Owes Me" backup.');
    }
    final currencies = decoded['map_currencies'] as Map? ?? {};
    final skipped = <String, int>{};
    final people = <ImportPerson>[];
    for (final row in (decoded['map_people'] as Map).values) {
      if (row is! Map) continue;
      final name = (row['name'] as String?)?.trim() ?? '';
      if (name.isEmpty) continue;
      final person = ImportPerson(
          id: row['id'] as String?,
          name: name,
          colorIndex: row['iou_color'] as int?,
          phone: row['iou_phone'] as String?,
          createdAt: DateTime.tryParse(row['iou_created'] as String? ?? ''));
      final seen = <String, int>{};
      for (final e in row['events'] as List? ?? []) {
        if (e is! Map || e['cents'] is! num || e['time'] is! num) continue;
        final currency = currencies[e['currencyId']];
        final symbol =
            currency is Map ? currency['shortName'] as String? : null;
        if (symbol != null && symbol != '₹') {
          final label = (currency as Map)['name'] as String? ?? symbol;
          skipped.update(label, (n) => n + 1, ifAbsent: () => 1);
          continue;
        }
        final signed = (e['cents'] as num).round();
        if (signed == 0) continue;
        final note = (e['name'] as String?)?.trim() ?? '';
        final kind = EntryKind.values
                .where((k) => k.name == e['iou_kind'] && k.sign * signed > 0)
                .firstOrNull ??
            (note.toLowerCase().contains('settle')
                ? (signed > 0 ? EntryKind.repaid : EntryKind.received)
                : (signed > 0 ? EntryKind.lent : EntryKind.borrowed));
        final time = (e['time'] as num).toInt();
        // Files without event IDs still get the same ID on every import.
        final key = '$name:$time:$signed';
        final n = seen.update(key, (v) => v + 1, ifAbsent: () => 0);
        person.events.add(ImportEvent(
            id: e['id'] as String? ??
                const Uuid().v5(Namespace.url.value, 'iou-import:$key:$n'),
            kind: kind,
            amountPaise: signed.abs(),
            date: DateTime.fromMillisecondsSinceEpoch(time),
            note: note.isEmpty ||
                    (kind.isRepayment &&
                        note == 'Settlement' &&
                        e['iou_kind'] != null)
                ? null
                : note,
            dueDate: DateTime.tryParse(e['iou_due_date'] as String? ?? ''),
            splitGroupId: e['iou_split_group'] as String?));
      }
      person.events.sort((a, b) => a.date.compareTo(b.date));
      people.add(person);
    }
    people.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return ImportPlan(people, skipped);
  }
}

class ImportFormatException implements Exception {
  const ImportFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ImportPlan {
  const ImportPlan(this.people, this.skippedCurrencies);
  final List<ImportPerson> people;
  final Map<String, int> skippedCurrencies;
  int get entryCount => people.fold(0, (n, p) => n + p.events.length);

  /// Adds what is not already in [book]: people are matched by ID, then by
  /// name; transactions by ID, so importing the same file twice adds nothing.
  /// Returns the number of transactions added.
  int apply(Ledger book, String owner) {
    const uuid = Uuid();
    final byName = {
      for (final p in book.people.values) p.name.trim().toLowerCase(): p.id
    };
    var added = 0;
    for (final (index, p) in people.indexed) {
      final id = (p.id != null && book.people.containsKey(p.id))
          ? p.id!
          : byName[p.name.toLowerCase()] ?? p.id ?? uuid.v4();
      book.people.putIfAbsent(id, () {
        byName[p.name.toLowerCase()] = id;
        return Person(
            id: id,
            userId: owner,
            name: p.name,
            phone: p.phone,
            avatarColorIndex: p.colorIndex ?? index,
            createdAt:
                p.createdAt ?? p.events.firstOrNull?.date ?? DateTime.now());
      });
      for (final e in p.events) {
        if (book.entries.containsKey(e.id)) continue;
        book.entries[e.id] = LedgerEntry(
            id: e.id,
            personId: id,
            kind: e.kind,
            amountPaise: e.amountPaise,
            date: e.date,
            note: e.note,
            dueDate: e.dueDate,
            splitGroupId: e.splitGroupId);
        added++;
      }
    }
    return added;
  }
}

class ImportPerson {
  ImportPerson(
      {this.id,
      required this.name,
      this.colorIndex,
      this.phone,
      this.createdAt});
  final String? id;
  final String name;
  final int? colorIndex;
  final String? phone;
  final DateTime? createdAt;
  final List<ImportEvent> events = [];
  int get netPaise => events.fold(0, (n, e) => n + e.kind.sign * e.amountPaise);
}

class ImportEvent {
  const ImportEvent(
      {required this.id,
      required this.kind,
      required this.amountPaise,
      required this.date,
      this.note,
      this.dueDate,
      this.splitGroupId});
  final String id;
  final EntryKind kind;
  final int amountPaise;
  final DateTime date;
  final String? note;
  final DateTime? dueDate;
  final String? splitGroupId;
}

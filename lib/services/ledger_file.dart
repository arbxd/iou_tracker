import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/ledger.dart';
import '../utils/money_format.dart';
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
                  'iou_date': e.date.toUtc().toIso8601String(),
                  'iou_note': e.note,
                  if (e.dueDate != null)
                    'iou_due_date': e.dueDate!.toIso8601String(),
                  if (e.splitGroupId != null) 'iou_split_group': e.splitGroupId,
                },
            ],
            'id': p.id,
            'name': p.name,
            'iou_color': p.avatarColorIndex,
            if (p.phone != null) 'iou_phone': p.phone,
            'iou_created': p.createdAt.toIso8601String(),
            'iou_created_utc': p.createdAt.toUtc().toIso8601String(),
          },
      },
      'people_ids': [for (final p in people) p.id],
      'version': 2,
    });
  }

  static ImportPlan parse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw.replaceAll('\uFEFF', '').trim());
    } on FormatException {
      throw const ImportFormatException('This file is not valid JSON.');
    }
    if (decoded is! Map || decoded['map_people'] is! Map) {
      throw const ImportFormatException(
        'This is not an IOU Tracker or "Who Owes Me" backup.',
      );
    }
    try {
      return _parseRows(decoded);
    } on ImportFormatException {
      rethrow;
    } on Object {
      throw const ImportFormatException(
        'The backup contains an invalid field.',
      );
    }
  }

  static DateTime? _createdDate(Map row) {
    final original = _optionalDate(row['iou_created']);
    final instant = _optionalDate(row['iou_created_utc']);
    return instant == null
        ? original
        : original?.isUtc == true
        ? instant.toUtc()
        : instant.toLocal();
  }

  /// Whether two moments are on the same day, in UTC or on this device: a date
  /// without a time may have been written as midnight in either.
  static bool _sameDay(DateTime a, DateTime b) {
    bool same(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;
    return same(a.toUtc(), b.toUtc()) || same(a.toLocal(), b.toLocal());
  }

  static DateTime? _optionalDate(Object? raw) =>
      raw == null ? null : DateTime.parse(raw as String);

  static ImportPlan _parseRows(Map decoded) {
    if (decoded['version'] != 2) {
      throw const ImportFormatException('Unsupported backup version.');
    }
    final rows = decoded['map_people'] as Map;
    final ids = decoded['people_ids'];
    if (ids != null &&
        (ids is! List ||
            ids.length != rows.length ||
            ids.toSet().length != rows.length ||
            !ids.every(rows.containsKey))) {
      throw const ImportFormatException('The contact list is incomplete.');
    }
    final currencies = decoded['map_currencies'] as Map;
    final skipped = <String, int>{};
    final people = <ImportPerson>[];
    final eventIds = <String>{};
    for (final item in rows.entries) {
      final row = item.value as Map;
      final id = item.key as String;
      final name = row['name'] as String;
      if (id.trim().isEmpty ||
          name.trim().isEmpty ||
          (row['id'] != null && row['id'] != id)) {
        throw const ImportFormatException('Invalid contact identity.');
      }
      final person = ImportPerson(
        id: id,
        native: row.keys.any((k) => k.toString().startsWith('iou_')),
        name: name,
        colorIndex: row['iou_color'] as int?,
        phone: row['iou_phone'] as String?,
        createdAt: _createdDate(row),
      );
      final seen = <String, int>{};
      for (final event in row['events'] as List) {
        final e = event as Map;
        final currencyId = e['currencyId'] as String;
        final currency = currencies[currencyId];
        if (currency is! Map || currency['shortName'] is! String) {
          throw const ImportFormatException('Unknown transaction currency.');
        }
        if (currency['shortName'] != '₹') {
          final label = (currency['name'] ?? currency['shortName']) as String;
          skipped.update(label, (n) => n + 1, ifAbsent: () => 1);
          continue;
        }
        final signed = e['cents'] as int;
        if (signed == 0 || signed < -maxEntryPaise || signed > maxEntryPaise) {
          throw const ImportFormatException('Invalid transaction amount.');
        }
        final note = e['name'] as String? ?? '';
        final nativeKind = e['iou_kind'] as String?;
        final kind = nativeKind != null
            ? EntryKind.values.byName(nativeKind)
            : (note.toLowerCase().contains('settle')
                  ? (signed > 0 ? EntryKind.repaid : EntryKind.received)
                  : (signed > 0 ? EntryKind.lent : EntryKind.borrowed));
        if (kind.sign * signed < 0) {
          throw const ImportFormatException(
            'Transaction direction is inconsistent.',
          );
        }
        final time = e['time'] as int;
        final moment = DateTime.fromMillisecondsSinceEpoch(time);
        var date = _optionalDate(e['iou_date'])?.toLocal() ?? moment;
        if (date.millisecondsSinceEpoch != time) {
          if (!_sameDay(date, moment)) {
            throw const ImportFormatException('Invalid transaction timestamp.');
          }
          // The date only names the day; the time says when on that day.
          date = moment;
        }
        final key = '${name.trim()}:$time:$signed';
        final n = seen.update(key, (v) => v + 1, ifAbsent: () => 0);
        final legacyId = e['id'] == null
            ? const Uuid().v5(Namespace.url.value, 'iou-import:$key:$n')
            : null;
        final eventId =
            e['id'] as String? ??
            const Uuid().v5(
              Namespace.url.value,
              jsonEncode([id, time, signed, n]),
            );
        if (eventId.trim().isEmpty || !eventIds.add(eventId)) {
          throw const ImportFormatException(
            'Duplicate or empty transaction ID.',
          );
        }
        person.events.add(
          ImportEvent(
            id: eventId,
            legacyId: legacyId,
            kind: kind,
            amountPaise: signed.abs(),
            date: date,
            note: e.containsKey('iou_note')
                ? e['iou_note'] as String?
                : (note.isEmpty ||
                          (kind.isRepayment &&
                              note == 'Settlement' &&
                              nativeKind != null)
                      ? null
                      : note),
            dueDate: _optionalDate(e['iou_due_date']),
            splitGroupId: e['iou_split_group'] as String?,
          ),
        );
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

  /// Native IDs always designate distinct people. Legacy imports may link to
  /// an existing contact only when the user chooses the destination.
  ImportPreview preview(
    Ledger original,
    String owner, {
    Map<String, String> links = const {},
    Set<String> useIncoming = const {},
    bool replace = false,
  }) {
    final book = replace ? Ledger() : original.copy();
    final conflicts = <String, (LedgerEntry, LedgerEntry)>{};
    var addedPeople = 0, addedEntries = 0, updated = 0;
    final destinations = <String>{};
    for (final (index, p) in people.indexed) {
      if (!replace &&
          !links.containsKey(p.id) &&
          p.candidates(original).isNotEmpty) {
        throw const ImportFormatException(
          'Choose a destination for each matching contact.',
        );
      }
      final id = replace ? p.id : links[p.id] ?? p.id;
      if (!destinations.add(id) ||
          (id != p.id &&
              (p.native ||
                  original.people.containsKey(p.id) ||
                  !original.people.containsKey(id)))) {
        throw const ImportFormatException(
          'Choose a separate destination for each contact.',
        );
      }
      if (!book.people.containsKey(id)) {
        book.people[id] = Person(
          id: id,
          userId: owner,
          name: p.name,
          phone: p.phone,
          avatarColorIndex: p.colorIndex ?? index,
          createdAt:
              p.createdAt ??
              p.events.firstOrNull?.date ??
              DateTime.fromMillisecondsSinceEpoch(0),
        );
        addedPeople++;
      }
      for (final e in p.events) {
        final legacy = book.entries[e.legacyId];
        final entryId =
            !book.entries.containsKey(e.id) && legacy?.personId == id
            ? legacy!.id
            : e.id;
        final incoming = LedgerEntry(
          id: entryId,
          personId: id,
          kind: e.kind,
          amountPaise: e.amountPaise,
          date: e.date,
          note: e.note,
          dueDate: e.dueDate,
          splitGroupId: e.splitGroupId,
        );
        final local = book.entries[entryId];
        if (local == null) {
          book.entries[entryId] = incoming;
          addedEntries++;
        } else if (local.personId != id) {
          throw const ImportFormatException(
            'A transaction ID belongs to another contact. Review the destination or restore the complete file.',
          );
        } else if (jsonEncode(local.toJson()) !=
            jsonEncode(incoming.toJson())) {
          conflicts[entryId] = (local, incoming);
          if (useIncoming.contains(entryId)) {
            book.entries[entryId] = incoming;
            updated++;
          }
        }
      }
    }
    book.validate(owner);
    return ImportPreview(book, addedPeople, addedEntries, updated, conflicts);
  }

  int apply(Ledger book, String owner, {Map<String, String> links = const {}}) {
    final result = preview(book, owner, links: links);
    result.writeTo(book);
    return result.addedEntries;
  }
}

class ImportPreview {
  const ImportPreview(
    this.book,
    this.addedPeople,
    this.addedEntries,
    this.updated,
    this.conflicts,
  );
  final Ledger book;
  final int addedPeople, addedEntries, updated;
  final Map<String, (LedgerEntry, LedgerEntry)> conflicts;
  void writeTo(Ledger target) {
    target.people
      ..clear()
      ..addAll(book.people);
    target.entries
      ..clear()
      ..addAll(book.entries);
  }
}

class ImportPerson {
  ImportPerson({
    required this.id,
    required this.native,
    required this.name,
    this.colorIndex,
    this.phone,
    this.createdAt,
  });
  final String id;
  final bool native;
  final String name;
  final int? colorIndex;
  final String? phone;
  final DateTime? createdAt;
  final List<ImportEvent> events = [];
  Iterable<Person> candidates(Ledger book) {
    if (native || book.people.containsKey(id)) return [];
    final owners = {
      for (final e in events) ...[
        book.entries[e.id]?.personId,
        book.entries[e.legacyId]?.personId,
      ],
    };
    final normalized = name.trim().toLowerCase();
    return book.people.values.where(
      (p) => owners.contains(p.id) || p.name.trim().toLowerCase() == normalized,
    );
  }

  int get netPaise =>
      events.fold(0, (n, e) => safeAdd(n, e.kind.sign * e.amountPaise));
}

class ImportEvent {
  const ImportEvent({
    required this.id,
    this.legacyId,
    required this.kind,
    required this.amountPaise,
    required this.date,
    this.note,
    this.dueDate,
    this.splitGroupId,
  });
  final String id;
  final String? legacyId;
  final EntryKind kind;
  final int amountPaise;
  final DateTime date;
  final String? note;
  final DateTime? dueDate;
  final String? splitGroupId;
}

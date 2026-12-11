import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../models/ledger.dart';
import '../models/person.dart';

/// Only map_people contains current entries. History includes deleted events.
class WhoOwesMeImporter {
  static ImportPlan parse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw.replaceFirst('\uFEFF', '').trim());
    } on FormatException {
      throw const ImportFormatException('This file is not valid JSON.');
    }
    if (decoded is! Map || decoded['map_people'] is! Map) {
      throw const ImportFormatException(
          'This does not look like a "Who Owes Me" backup.');
    }
    final currencies = decoded['map_currencies'] as Map? ?? {};
    final skipped = <String, int>{};
    final people = <ImportPerson>[];
    for (final row in (decoded['map_people'] as Map).values) {
      if (row is! Map) continue;
      final name = (row['name'] as String?)?.trim() ?? '';
      if (name.isEmpty) continue;
      final person = ImportPerson(name);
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
        final paise = (e['cents'] as num).round();
        if (paise == 0) continue;
        final note = (e['name'] as String?)?.trim() ?? '';
        final kind = note.toLowerCase().contains('settle')
            ? (paise > 0 ? EntryKind.repaid : EntryKind.received)
            : (paise > 0 ? EntryKind.lent : EntryKind.borrowed);
        person.events.add(ImportEvent(
            kind,
            paise.abs(),
            DateTime.fromMillisecondsSinceEpoch((e['time'] as num).toInt()),
            note.isEmpty ? null : note));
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

  int apply(Ledger book, String owner) {
    const uuid = Uuid();
    final names = {
      for (final p in book.people.values) p.name.trim().toLowerCase(): p.id
    };
    final occurrences = <String, int>{};
    final consumed = <String>{};
    var added = 0;
    for (final (index, p) in people.indexed) {
      final name = p.name.toLowerCase();
      final id = names.putIfAbsent(name, () => uuid.v4());
      book.people.putIfAbsent(
          id,
          () => Person(
              id: id,
              userId: owner,
              name: p.name,
              avatarColorIndex: index,
              createdAt: p.events.firstOrNull?.date ?? DateTime.now()));
      final existing = book
          .history(id)
          .where((row) => !row.id.startsWith('import:'))
          .toList();
      for (final e in p.events) {
        final key = jsonEncode(
            [name, e.date.millisecondsSinceEpoch, e.kind.name, e.amountPaise]);
        final n = occurrences.update(key, (v) => v + 1, ifAbsent: () => 0);
        final source = uuid.v5(Namespace.url.value, 'who-owes-me:$key:$n');
        final known = !book.imported.add(source);
        final entryId = 'import:$source';
        if (book.entries.containsKey(entryId)) continue;
        final sameTime = existing
            .where((row) => !consumed.contains(row.id) && row.date == e.date);
        final match = sameTime
            .where(
                (row) => row.kind == e.kind && row.amountPaise == e.amountPaise)
            .firstOrNull;
        if (match != null) {
          consumed.add(match.id);
          continue;
        }
        // Recognize the v1 importer's FIFO fragments (and any borrowed remainder).
        if (e.kind.isRepayment) {
          final fragments = sameTime
              .where(
                  (row) => row.note == e.note && row.kind.sign == e.kind.sign)
              .toList();
          if (fragments.fold<int>(0, (n, row) => n + row.amountPaise) ==
              e.amountPaise) {
            consumed.addAll(fragments.map((row) => row.id));
            continue;
          }
        }
        if (known) {
          continue; // Keep a deliberate edit or deletion across reimports.
        }
        // A deterministic ID also identifies overlapping imports when copying accounts.
        book.entries[entryId] = LedgerEntry(
            id: entryId,
            personId: id,
            kind: e.kind,
            amountPaise: e.amountPaise,
            date: e.date,
            note: e.note);
        added++;
      }
    }
    return added;
  }
}

class ImportPerson {
  ImportPerson(this.name);
  final String name;
  final List<ImportEvent> events = [];
  int get netPaise => events.fold(0, (n, e) => n + e.kind.sign * e.amountPaise);
}

class ImportEvent {
  const ImportEvent(this.kind, this.amountPaise, this.date, this.note);
  final EntryKind kind;
  final int amountPaise;
  final DateTime date;
  final String? note;
}

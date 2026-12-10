import 'dart:convert';

/// Parses a backup exported from the "Who Owes Me" app into an [ImportPlan].
///
/// The export is JSON. Only `map_people` (each person's current entries) is
/// used; `history` is an audit log of edits and deletions and is ignored.
///
/// Each entry has `cents` (positive = they owe you, negative = you owe them
/// or they paid you back), `time` (ms since epoch), an optional `name`
/// (description) and a `currencyId`.
///
/// Mapping, processed per person in time order:
/// * positive entry            → a "lent" debt.
/// * negative "Settlement"     → a payment against that person's oldest
///                               unpaid lent debts; anything left over
///                               becomes a "borrowed" debt.
/// * any other negative entry  → a "borrowed" debt.
///
/// This keeps every person's net balance identical to the old app.
class WhoOwesMeImporter {
  WhoOwesMeImporter._();

  static ImportPlan parse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw.replaceFirst('﻿', '').trim());
    } on FormatException {
      throw const ImportFormatException('This file is not valid JSON.');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['map_people'] is! Map<String, dynamic>) {
      throw const ImportFormatException(
          'This does not look like a "Who Owes Me" backup.');
    }

    final currencies = (decoded['map_currencies'] as Map?) ?? const {};
    final skippedCurrencies = <String, int>{};
    final people = <ImportPerson>[];

    for (final rawPerson in (decoded['map_people'] as Map).values) {
      if (rawPerson is! Map) continue;
      final name = (rawPerson['name'] as String?)?.trim() ?? '';
      if (name.isEmpty) continue;

      final events = <Map>[
        for (final e in (rawPerson['events'] as List? ?? const []))
          if (e is Map && e['cents'] is num && e['time'] is num) e,
      ]..sort((a, b) => (a['time'] as num).compareTo(b['time'] as num));

      final person = ImportPerson(name);
      for (final e in events) {
        final currency = currencies[e['currencyId']];
        final symbol =
            currency is Map ? currency['shortName'] as String? : null;
        if (symbol != null && symbol != '₹') {
          final label = (currency as Map)['name'] as String? ?? symbol;
          skippedCurrencies[label] = (skippedCurrencies[label] ?? 0) + 1;
          continue;
        }
        _apply(person, e);
      }
      people.add(person);
    }

    people.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return ImportPlan(people, skippedCurrencies);
  }

  static void _apply(ImportPerson person, Map e) {
    final paise = (e['cents'] as num).round();
    if (paise == 0) return;
    final at = DateTime.fromMillisecondsSinceEpoch((e['time'] as num).toInt());
    final description = (e['name'] as String?)?.trim();
    final note =
        (description == null || description.isEmpty) ? null : description;

    if (paise > 0) {
      person.debts.add(ImportDebt(
          lent: true, amountPaise: paise, description: note, createdAt: at));
      return;
    }

    var remaining = -paise;
    if (_isSettlement(note)) {
      for (final debt in person.debts) {
        if (remaining == 0) break;
        if (!debt.lent || debt.outstandingPaise == 0) continue;
        final pay = remaining < debt.outstandingPaise
            ? remaining
            : debt.outstandingPaise;
        debt.payments.add(ImportPayment(pay, note ?? 'Settlement', at));
        remaining -= pay;
      }
    }
    if (remaining > 0) {
      person.debts.add(ImportDebt(
          lent: false,
          amountPaise: remaining,
          description: note,
          createdAt: at));
    }
  }

  static bool _isSettlement(String? note) =>
      note != null && note.toLowerCase().contains('settle');
}

class ImportFormatException implements Exception {
  final String message;
  const ImportFormatException(this.message);
  @override
  String toString() => message;
}

class ImportPlan {
  final List<ImportPerson> people;

  /// Entries skipped because they are not in rupees, by currency name.
  final Map<String, int> skippedCurrencies;

  ImportPlan(this.people, this.skippedCurrencies);

  int get debtCount => people.fold(0, (n, p) => n + p.debts.length);
  int get paymentCount => people.fold(
      0, (n, p) => n + p.debts.fold(0, (m, d) => m + d.payments.length));
}

class ImportPerson {
  final String name;
  final List<ImportDebt> debts = [];
  ImportPerson(this.name);

  /// Positive = they owe you, negative = you owe them.
  int get netPaise => debts.fold(
      0, (n, d) => n + (d.lent ? d.outstandingPaise : -d.outstandingPaise));
}

class ImportDebt {
  final bool lent;
  final int amountPaise;
  final String? description;
  final DateTime createdAt;
  final List<ImportPayment> payments = [];

  ImportDebt({
    required this.lent,
    required this.amountPaise,
    required this.description,
    required this.createdAt,
  });

  int get paidPaise => payments.fold(0, (n, p) => n + p.amountPaise);
  int get outstandingPaise => amountPaise - paidPaise;
  String get status => paidPaise == 0
      ? 'pending'
      : outstandingPaise == 0
          ? 'paid'
          : 'partially_paid';
}

class ImportResult {
  final int peopleCreated;
  final int debtsAdded;
  final int debtsSkipped;
  const ImportResult({
    required this.peopleCreated,
    required this.debtsAdded,
    required this.debtsSkipped,
  });
}

class ImportPayment {
  final int amountPaise;
  final String note;
  final DateTime createdAt;
  ImportPayment(this.amountPaise, this.note, this.createdAt);
}

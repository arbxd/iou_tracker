import 'expense_split.dart';
import 'person.dart';

/// A positive balance means the other person owes you money.
enum EntryKind {
  lent(1, 'Lent'),
  borrowed(-1, 'Borrowed'),
  received(-1, 'Repayment received'),
  repaid(1, 'Repayment sent');

  const EntryKind(this.sign, this.label);
  final int sign;
  final String label;
  bool get isRepayment => this == received || this == repaid;
}

class LedgerEntry {
  const LedgerEntry(
      {required this.id,
      required this.personId,
      required this.kind,
      required this.amountPaise,
      required this.date,
      this.note,
      this.dueDate,
      this.splitGroupId});

  final String id;
  final String personId;
  final EntryKind kind;
  final int amountPaise;
  final DateTime date;
  final String? note;
  final DateTime? dueDate;
  final String? splitGroupId;
  int get signedPaise => kind.sign * amountPaise;

  Map<String, dynamic> toJson() => {
        'id': id,
        'person_id': personId,
        'kind': kind.name,
        'paise': amountPaise,
        'date': date.toUtc().toIso8601String(),
        'note': note,
        'due_date': dueDate?.toIso8601String(),
        'split_group_id': splitGroupId,
      };

  factory LedgerEntry.fromJson(Map<String, dynamic> json) => LedgerEntry(
        id: json['id'] as String,
        personId: json['person_id'] as String,
        kind: EntryKind.values.byName(json['kind'] as String),
        amountPaise: json['paise'] as int,
        date: DateTime.parse(json['date'] as String).toLocal(),
        note: json['note'] as String?,
        dueDate: json['due_date'] == null
            ? null
            : DateTime.parse(json['due_date'] as String),
        splitGroupId: json['split_group_id'] as String?,
      );
}

class Ledger {
  Ledger(
      {Map<String, Person>? people,
      Map<String, LedgerEntry>? entries,
      Set<String>? imported,
      Set<String>? copiedAccounts})
      : people = {...?people},
        entries = {...?entries},
        imported = {...?imported},
        copiedAccounts = {...?copiedAccounts};

  final Map<String, Person> people;
  final Map<String, LedgerEntry> entries;
  final Set<String> imported;
  final Set<String> copiedAccounts;

  Ledger copy() => Ledger(
      people: people,
      entries: entries,
      imported: imported,
      copiedAccounts: copiedAccounts);

  List<LedgerEntry> history([String? personId]) {
    final result = entries.values
        .where((e) => personId == null || e.personId == personId)
        .toList();
    result.sort((a, b) {
      final order = b.date.compareTo(a.date);
      return order == 0 ? b.id.compareTo(a.id) : order;
    });
    return result;
  }

  Map<String, int> get balances {
    final totals = {for (final id in people.keys) id: 0};
    for (final entry in entries.values) {
      totals[entry.personId] = totals[entry.personId]! + entry.signedPaise;
    }
    return totals;
  }

  static String describeBalance(String name, int paise) {
    if (paise == 0) return 'Settled';
    final amount = formatPaise(paise.abs());
    return paise > 0 ? '$name owes you $amount' : 'You owe $name $amount';
  }

  void validate(String owner) {
    for (final p in people.values) {
      if (p.userId != owner || p.name.trim().isEmpty || p.id.isEmpty) {
        throw const FormatException('Invalid person in ledger.');
      }
    }
    for (final entry in entries.values) {
      if (!people.containsKey(entry.personId) ||
          entry.id.isEmpty ||
          entry.amountPaise <= 0 ||
          entry.amountPaise > 999999999999) {
        throw const FormatException('Invalid transaction in ledger.');
      }
    }
  }

  Map<String, dynamic> toJson() => {
        'schema': 1,
        'people': people.values.map((p) => p.toJson()).toList(),
        'entries': entries.values.map((e) => e.toJson()).toList(),
        'imported': imported.toList(),
        'copied_accounts': copiedAccounts.toList(),
      };

  factory Ledger.fromJson(Map<String, dynamic> json, String owner) {
    if (json['schema'] != 1) {
      throw const FormatException('Unsupported ledger version.');
    }
    final book = Ledger(
        imported: (json['imported'] as List).cast<String>().toSet(),
        copiedAccounts:
            (json['copied_accounts'] as List).cast<String>().toSet());
    for (final row in json['people'] as List) {
      final p = Person.fromJson(Map<String, dynamic>.from(row as Map));
      if (book.people.containsKey(p.id)) {
        throw const FormatException('Duplicate person.');
      }
      book.people[p.id] = p;
    }
    for (final row in json['entries'] as List) {
      final e = LedgerEntry.fromJson(Map<String, dynamic>.from(row as Map));
      if (book.entries.containsKey(e.id)) {
        throw const FormatException('Duplicate transaction.');
      }
      book.entries[e.id] = e;
    }
    book.validate(owner);
    return book;
  }

  void copyAccount(Ledger source, {required String from, required String to}) {
    source.validate(from);
    if (copiedAccounts.contains(from)) {
      throw StateError('This account was already copied.');
    }
    if (people.keys.any(source.people.containsKey) ||
        entries.keys.any(source.entries.containsKey)) {
      throw StateError(
          'Some IDs already exist on this device. No records were copied.');
    }
    for (final p in source.people.values) {
      people[p.id] = Person.fromJson({...p.toJson(), 'user_id': to});
    }
    entries.addAll(source.entries);
    imported.addAll(source.imported);
    copiedAccounts.add(from);
    final after = balances;
    for (final e in source.balances.entries) {
      if (after[e.key] != e.value) {
        throw StateError('Balance mismatch; copy cancelled.');
      }
    }
  }
}

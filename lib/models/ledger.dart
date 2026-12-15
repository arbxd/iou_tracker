import 'dart:collection';

import 'package:characters/characters.dart';

import '../utils/money_format.dart';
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
  const LedgerEntry({
    required this.id,
    required this.personId,
    required this.kind,
    required this.amountPaise,
    required this.date,
    this.note,
    this.dueDate,
    this.splitGroupId,
  });

  /// The longest note that can be entered, in characters as people see them.
  static const maxNoteLength = 500;

  final String id;
  final String personId;
  final EntryKind kind;
  final int amountPaise;
  final DateTime date;
  final String? note;
  final DateTime? dueDate;
  final String? splitGroupId;
  int get signedPaise => kind.sign * amountPaise;

  LedgerEntry copy() => LedgerEntry(
    id: id,
    personId: personId,
    kind: kind,
    amountPaise: amountPaise,
    date: date,
    note: note,
    dueDate: dueDate,
    splitGroupId: splitGroupId,
  );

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

/// A map that counts its changes, so [Ledger] knows when its cached
/// balances and history are out of date.
class _TrackedMap<V> extends MapBase<String, V> {
  _TrackedMap(this._onChange, Map<String, V>? initial) : _map = {...?initial};
  final Map<String, V> _map;
  final void Function() _onChange;

  @override
  V? operator [](Object? key) => _map[key];
  @override
  void operator []=(String key, V value) {
    _map[key] = value;
    _onChange();
  }

  @override
  V? remove(Object? key) {
    if (!_map.containsKey(key)) return null;
    _onChange();
    return _map.remove(key);
  }

  @override
  void clear() {
    _map.clear();
    _onChange();
  }

  @override
  Iterable<String> get keys => _map.keys;
  @override
  Iterable<V> get values => _map.values;
  @override
  int get length => _map.length;
  @override
  bool containsKey(Object? key) => _map.containsKey(key);
}

class Ledger {
  Ledger({Map<String, Person>? people, Map<String, LedgerEntry>? entries}) {
    this.people = _TrackedMap(_changed, people);
    this.entries = _TrackedMap(_changed, entries);
  }

  late final Map<String, Person> people;
  late final Map<String, LedgerEntry> entries;

  // Derived data, built on first use and dropped on any change, so screens
  // can ask for it on every rebuild.
  List<LedgerEntry>? _history;
  Map<String, List<LedgerEntry>>? _byPerson;
  Map<String, int>? _balances;
  Map<String, int>? _unpaid;

  void _changed() {
    _history = null;
    _byPerson = null;
    _balances = null;
    _unpaid = null;
  }

  /// A ledger that shares nothing with this one.
  Ledger copy() => Ledger(
    people: {for (final e in people.entries) e.key: e.value.copyWith()},
    entries: {for (final e in entries.entries) e.key: e.value.copy()},
  );

  static int _newestFirst(LedgerEntry a, LedgerEntry b) {
    final order = b.date.compareTo(a.date);
    return order == 0 ? b.id.compareTo(a.id) : order;
  }

  /// Transactions newest first, for everyone or one person. Read-only.
  List<LedgerEntry> history([String? personId]) {
    final all = _history ??= UnmodifiableListView(
      entries.values.toList()..sort(_newestFirst),
    );
    if (personId == null) return all;
    final index = _byPerson ??= () {
      final groups = <String, List<LedgerEntry>>{};
      for (final e in all) {
        (groups[e.personId] ??= []).add(e);
      }
      return {
        for (final g in groups.entries) g.key: UnmodifiableListView(g.value),
      };
    }();
    return index[personId] ?? const [];
  }

  /// Each person's balance; positive means they owe you. Read-only.
  Map<String, int> get balances => _balances ??= () {
    final totals = {for (final id in people.keys) id: 0};
    for (final entry in entries.values) {
      totals[entry.personId] = safeAdd(
        totals[entry.personId]!,
        entry.signedPaise,
      );
    }
    return UnmodifiableMapView(totals);
  }();

  /// What is still unpaid of each loan you made, by transaction ID; loans
  /// paid off in full are left out. Read-only.
  ///
  /// Payments settle the oldest debt first, in either direction: a
  /// repayment received pays off the earliest open loans, and money you
  /// borrow from someone first cancels out what they owe you. Together they
  /// never exceed the person's balance (an overpaid repayment can make up
  /// the rest, but it is not a loan).
  Map<String, int> get unpaidLoans => _unpaid ??= () {
    final unpaid = <String, int>{};
    for (final personId in people.keys) {
      // Open amounts, oldest first: positive while they owe you, negative
      // while you owe them. Only loans you made carry an ID.
      final open = ListQueue<(String?, int)>();
      for (final e in history(personId).reversed) {
        var amount = e.signedPaise;
        while (amount != 0 &&
            open.isNotEmpty &&
            open.first.$2.sign != amount.sign) {
          final (id, rest) = open.removeFirst();
          final left = safeAdd(rest, amount);
          if (left.sign == rest.sign && left != 0) {
            open.addFirst((id, left));
            amount = 0;
          } else {
            amount = left;
          }
        }
        if (amount != 0) {
          open.addLast((e.kind == EntryKind.lent ? e.id : null, amount));
        }
      }
      for (final (id, rest) in open) {
        if (id != null && rest > 0) unpaid[id] = rest;
      }
    }
    return UnmodifiableMapView(unpaid);
  }();

  /// The balances of everyone affected if [next] were saved in place of
  /// [previous] (an edit), or added when [previous] is null. Nothing is
  /// changed.
  Map<String, int> balancesAfter({LedgerEntry? previous, LedgerEntry? next}) {
    final after = <String, int>{};
    void apply(String personId, int delta) => after[personId] = safeAdd(
      after[personId] ?? balances[personId] ?? 0,
      delta,
    );
    if (previous != null) apply(previous.personId, -previous.signedPaise);
    if (next != null) apply(next.personId, next.signedPaise);
    return after;
  }

  /// The people whose balance would switch sides (they owed you and now you
  /// owe them, or the reverse) if [next] replaced [previous], described as
  /// they would read afterwards.
  List<String> reversals({LedgerEntry? previous, LedgerEntry? next}) => [
    for (final e in balancesAfter(previous: previous, next: next).entries)
      if ((balances[e.key] ?? 0) != 0 &&
          e.value != 0 &&
          (balances[e.key] ?? 0).sign != e.value.sign)
        describeBalance(people[e.key]?.name ?? '', e.value),
  ];

  static String describeBalance(String name, int paise) {
    if (paise == 0) return 'Settled';
    final amount = formatMoney(paise.abs());
    return paise > 0 ? '$name owes you $amount' : 'You owe $name $amount';
  }

  void validate(String owner) {
    for (final p in people.values) {
      if (p.userId != owner || p.name.trim().isEmpty || p.id.isEmpty) {
        throw const FormatException('Invalid person in ledger.');
      }
    }
    // Adding up every amount, whatever its direction, covers any balance,
    // running balance or total the app can show.
    var total = 0;
    for (final entry in entries.values) {
      if (!people.containsKey(entry.personId) ||
          entry.id.isEmpty ||
          entry.amountPaise <= 0 ||
          entry.amountPaise > maxEntryPaise) {
        throw const FormatException('Invalid transaction in ledger.');
      }
      total = safeAdd(total, entry.amountPaise);
    }
  }

  /// Throws when a name or note that is new or different from [previous] is
  /// too long. Separate from [validate], which also runs on saved ledgers and
  /// backups: a long note from before the limit must not stop those opening.
  void checkTextLimits(Ledger previous) {
    for (final p in people.values) {
      if (p.name != previous.people[p.id]?.name &&
          p.name.characters.length > Person.maxNameLength) {
        throw const FormatException(
          'Names can have up to ${Person.maxNameLength} characters.',
        );
      }
    }
    for (final e in entries.values) {
      final note = e.note;
      if (note != null &&
          note != previous.entries[e.id]?.note &&
          note.characters.length > LedgerEntry.maxNoteLength) {
        throw const FormatException(
          'Notes can have up to ${LedgerEntry.maxNoteLength} characters.',
        );
      }
    }
  }

  Map<String, dynamic> toJson() => {
    'schema': 1,
    'people': people.values.map((p) => p.toJson()).toList(),
    'entries': entries.values.map((e) => e.toJson()).toList(),
    // Required by v1.0.2 readers of Drive backups; no longer used.
    'imported': const [],
    'copied_accounts': const [],
  };

  /// [adopt] assigns every person to [owner], e.g. for a backup written by
  /// an older version that keyed people by Google account.
  factory Ledger.fromJson(
    Map<String, dynamic> json,
    String owner, {
    bool adopt = false,
  }) {
    if (json['schema'] != 1) {
      throw const FormatException('Unsupported ledger version.');
    }
    final book = Ledger();
    for (final row in json['people'] as List) {
      final p = Person.fromJson({
        ...Map<String, dynamic>.from(row as Map),
        if (adopt) 'user_id': owner,
      });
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
}

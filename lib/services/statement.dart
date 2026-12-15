import 'package:intl/intl.dart';

import '../models/ledger.dart';
import '../models/person.dart';
import '../utils/money_format.dart';

/// Spreadsheet statements and reminder messages, built from the ledger.
class Statement {
  Statement._();

  static String fileName(DateTime now, {Person? person}) {
    final date = DateFormat('yyyy-MM-dd').format(now);
    final who = person == null ? '' : '-${_safeName(person.name)}';
    return 'IOU-Statement$who-$date.csv';
  }

  /// Letters (in any script) and digits, joined by single dashes, so the
  /// name is safe in a file name on every platform: "आशा" stays "आशा".
  static String _safeName(String name) {
    final words = name
        .split(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true))
        .where((w) => w.isNotEmpty);
    return words.isEmpty ? 'person' : words.join('-');
  }

  /// A CSV statement, oldest first, with each person's running balance.
  /// Amounts are plain numbers in rupees so spreadsheets can add them up;
  /// "Effect" is positive when it adds to what that person owes you.
  static String csv(Ledger book, {String? personId}) {
    final rows = <List<String>>[
      [
        'Date',
        'Person',
        'Type',
        'Note',
        'Amount (INR)',
        'Effect (INR)',
        'Balance after (INR)',
        'Due date',
      ],
    ];
    final running = <String, int>{};
    final day = DateFormat('yyyy-MM-dd HH:mm');
    final due = DateFormat('yyyy-MM-dd');
    for (final e in book.history(personId).reversed) {
      final balance = running[e.personId] = safeAdd(
        running[e.personId] ?? 0,
        e.signedPaise,
      );
      rows.add([
        day.format(e.date),
        book.people[e.personId]?.name ?? '',
        e.kind.label,
        e.note ?? '',
        _rupees(e.amountPaise),
        _rupees(e.signedPaise),
        _rupees(balance),
        e.dueDate == null ? '' : due.format(e.dueDate!),
      ]);
    }
    // The byte order mark makes Excel read names and ₹ as UTF-8.
    return '﻿${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n';
  }

  static String _rupees(int paise) {
    final sign = paise < 0 ? '-' : '';
    final p = paise.abs();
    return '$sign${p ~/ 100}.${(p % 100).toString().padLeft(2, '0')}';
  }

  /// Quotes a field when needed. Text that a spreadsheet would run as a
  /// formula (=, +, -, @ at the start) gets a leading apostrophe; numbers
  /// such as -12.50 are left alone.
  static String _cell(String value) {
    var v = value;
    if (v.isNotEmpty &&
        '=+-@\t\r'.contains(v[0]) &&
        !RegExp(r'^-?\d+(\.\d+)?$').hasMatch(v)) {
      v = "'$v";
    }
    if (RegExp(r'[",\r\n]').hasMatch(v) || v != v.trim()) {
      v = '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }

  /// A friendly reminder to someone who owes you, for the user to review
  /// and send themselves. Null when they owe you nothing.
  static String? reminder(Ledger book, String personId, DateTime now) {
    final person = book.people[personId];
    final balance = book.balances[personId] ?? 0;
    if (person == null || balance <= 0) return null;
    final first = person.name.trim().split(RegExp(r'\s+')).first;
    final lines = <String>[
      'Hi $first, a quick reminder that ${formatMoney(balance)} is still '
          'pending from you (as of ${DateFormat('d MMM yyyy').format(now)}).',
    ];
    final today = DateTime(now.year, now.month, now.day);
    final unpaid = book.unpaidLoans;
    final overdue = book
        .history(personId)
        .where(
          (e) =>
              unpaid.containsKey(e.id) &&
              e.dueDate != null &&
              e.dueDate!.isBefore(today),
        )
        .toList();
    if (overdue.isNotEmpty) {
      final oldest = overdue.last;
      lines.add(
        '${oldest.note == null ? 'Part of it' : '"${oldest.note}"'}'
        ' was due on ${DateFormat('d MMM').format(oldest.dueDate!)}.',
      );
    }
    lines.add('Thanks!');
    return lines.join(' ');
  }
}

import '../models/debt.dart';
import '../models/ledger.dart';
import '../models/payment.dart';
import '../models/person.dart';

/// v1 stored local wall-clock times as UTC. Keep the displayed date and time.
DateTime _wallTime(DateTime d) => DateTime(d.year, d.month, d.day, d.hour,
    d.minute, d.second, d.millisecond, d.microsecond);

Ledger convertLegacy(Map<String, dynamic> rows, String owner) {
  final book = Ledger();
  for (final row in rows['people'] as List) {
    final person = Person.fromJson(row);
    book.people[person.id] = person;
  }
  final byDebt = <String, List<Payment>>{};
  for (final row in rows['payments'] as List) {
    final p = Payment.fromJson(row);
    (byDebt[p.debtId] ??= []).add(p);
  }
  final expected = <String, int>{};
  for (final row in rows['debts'] as List) {
    final d = Debt.fromJson(row);
    if (d.userId != owner) {
      throw const FormatException('Debt belongs to another account.');
    }
    final lent = d.type == DebtType.lent;
    final amount = (d.amount * 100).round();
    // The old dashboard excluded paid rows, even if a user overpaid.
    final paid =
        d.status == DebtStatus.paid ? amount : (d.amountPaid * 100).round();
    expected.update(d.personId, (v) => v + (lent ? 1 : -1) * (amount - paid),
        ifAbsent: () => (lent ? 1 : -1) * (amount - paid));
    book.entries[d.id] = LedgerEntry(
        id: d.id,
        personId: d.personId,
        kind: lent ? EntryKind.lent : EntryKind.borrowed,
        amountPaise: amount,
        date: _wallTime(d.createdAt),
        note: d.description,
        dueDate: d.dueDate == null ? null : _wallTime(d.dueDate!),
        splitGroupId: d.splitGroupId);
    var recorded = 0;
    var lastDate = _wallTime(d.createdAt);
    for (final p in byDebt.remove(d.id) ?? <Payment>[]) {
      final paise = (p.amount * 100).round();
      recorded += paise;
      final date = _wallTime(p.createdAt);
      if (date.isAfter(lastDate)) lastDate = date;
      final id = 'payment:${p.id}';
      book.entries[id] = LedgerEntry(
          id: id,
          personId: d.personId,
          kind: lent ? EntryKind.received : EntryKind.repaid,
          amountPaise: paise,
          date: date,
          note: p.note);
    }
    // Mark fully paid wrote only amount_paid. Preserve explicit payments too,
    // even for older inconsistent or overpaid records; never count both twice.
    final missing = paid - recorded;
    if (missing != 0) {
      final id = 'adjustment:${d.id}';
      book.entries[id] = LedgerEntry(
          id: id,
          personId: d.personId,
          kind: (missing > 0) == lent ? EntryKind.received : EntryKind.repaid,
          amountPaise: missing.abs(),
          date: lastDate,
          note: 'Legacy balance adjustment (settlement date not recorded)');
    }
  }
  book.validate(owner);
  final totals = book.balances;
  if (byDebt.isNotEmpty ||
      expected.entries.any((e) => e.value != totals[e.key])) {
    throw const FormatException('Legacy balances could not be verified.');
  }
  return book;
}

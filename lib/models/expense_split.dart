import '../utils/money_format.dart';

const maxEntryPaise = 999999999999;

class ExpenseSplit {
  /// Key for the user's own share. It counts towards the total but nobody
  /// owes it, so no ledger entry is made for it.
  static const me = '__me__';

  final int totalPaise;
  final Map<String, int> sharesInPaise;

  ExpenseSplit._(this.totalPaise, Map<String, int> shares)
    : sharesInPaise = Map.unmodifiable(shares);

  /// Splits [total] equally. With [includeMe] the user takes one share too,
  /// placed last so any leftover paise fall on the others.
  factory ExpenseSplit.equal(
    String total,
    Set<String> personIds, {
    bool includeMe = false,
  }) {
    final totalPaise = parsePaise(total);
    final ids = [...personIds.where((id) => id != me), if (includeMe) me];
    if (ids.isEmpty) return ExpenseSplit._(totalPaise, {});

    final baseShare = totalPaise ~/ ids.length;
    final extraPaise = totalPaise % ids.length;
    return ExpenseSplit._(totalPaise, {
      for (final (index, personId) in ids.indexed)
        personId: baseShare + (index < extraPaise ? 1 : 0),
    });
  }

  bool get includesMe => sharesInPaise.containsKey(me);

  int get myPaise => sharesInPaise[me] ?? 0;

  /// The shares other people owe: everything except the user's own.
  Map<String, int> get owedShares => {
    for (final e in sharesInPaise.entries)
      if (e.key != me) e.key: e.value,
  };

  factory ExpenseSplit.custom(String total, Map<String, String> amounts) {
    return ExpenseSplit._(parsePaise(total), {
      for (final entry in amounts.entries) entry.key: parsePaise(entry.value),
    });
  }

  int get allocatedPaise =>
      sharesInPaise.values.fold(0, (sum, share) => sum + share);

  void validate() {
    if (totalPaise <= 0) {
      throw const FormatException('Please enter a valid total amount');
    }
    if (owedShares.isEmpty || sharesInPaise.length < 2) {
      throw FormatException(
        includesMe
            ? 'Select at least 1 person to split with'
            : 'Select at least 2 people to split',
      );
    }
    if (sharesInPaise.values.any((share) => share <= 0)) {
      throw const FormatException('Assign at least ₹0.01 to each person');
    }
    if (owedShares.values.any((share) => share > maxEntryPaise)) {
      throw const FormatException(
        'A share exceeds the maximum transaction amount.',
      );
    }
    if (allocatedPaise != totalPaise) {
      throw FormatException('Shares must add up to ${formatMoney(totalPaise)}');
    }
  }
}

final _amountPattern = RegExp(r'^(\d*)(?:\.(\d{0,2}))?$');

int parsePaise(String text) {
  final match = _amountPattern.firstMatch(text.trim());
  if (match == null) return 0;
  final fraction = (match[2] ?? '').padRight(2, '0');
  final value = int.tryParse('${match[1]}$fraction') ?? 0;
  return value >= 0 && value <= 9007199254740991 ? value : 0;
}

String formatPaise(int paise, {String symbol = '₹'}) {
  final absolute = paise.abs();
  final fraction = (absolute % 100).toString().padLeft(2, '0');
  return '${paise < 0 ? '-' : ''}$symbol${absolute ~/ 100}.$fraction';
}

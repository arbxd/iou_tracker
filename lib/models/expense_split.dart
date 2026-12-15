import '../utils/money_format.dart';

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
  ///
  /// The leftover paise go to consecutive people starting at [firstExtra],
  /// wrapping around. Pass a random number for each new split so the same
  /// people do not always pay more.
  factory ExpenseSplit.equal(
    String total,
    Set<String> personIds, {
    bool includeMe = false,
    int firstExtra = 0,
  }) {
    final totalPaise = parsePaise(total);
    final others = personIds.where((id) => id != me).toList();
    final count = others.length + (includeMe ? 1 : 0);
    if (count == 0) return ExpenseSplit._(totalPaise, {});

    final baseShare = totalPaise ~/ count;
    // Always fewer than the shares, so never more than one for each other.
    final extraPaise = totalPaise % count;
    return ExpenseSplit._(totalPaise, {
      for (final (index, personId) in others.indexed)
        personId:
            baseShare +
            ((index - firstExtra) % others.length < extraPaise ? 1 : 0),
      if (includeMe) me: baseShare,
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

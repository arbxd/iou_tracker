class ExpenseSplit {
  final int totalPaise;
  final Map<String, int> sharesInPaise;

  ExpenseSplit._(this.totalPaise, Map<String, int> shares)
      : sharesInPaise = Map.unmodifiable(shares);

  factory ExpenseSplit.equal(String total, Set<String> personIds) {
    final totalPaise = parsePaise(total);
    if (personIds.isEmpty) return ExpenseSplit._(totalPaise, {});

    final baseShare = totalPaise ~/ personIds.length;
    final extraPaise = totalPaise % personIds.length;
    return ExpenseSplit._(totalPaise, {
      for (final (index, personId) in personIds.indexed)
        personId: baseShare + (index < extraPaise ? 1 : 0),
    });
  }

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
    if (sharesInPaise.length < 2) {
      throw const FormatException('Select at least 2 people to split');
    }
    if (sharesInPaise.values.any((share) => share <= 0)) {
      throw const FormatException('Assign at least ₹0.01 to each person');
    }
    if (allocatedPaise != totalPaise) {
      throw FormatException('Shares must add up to ${formatPaise(totalPaise)}');
    }
  }
}

final _amountPattern = RegExp(r'^(\d*)(?:\.(\d{0,2}))?$');

int parsePaise(String text) {
  final match = _amountPattern.firstMatch(text.trim());
  if (match == null) return 0;
  final fraction = (match[2] ?? '').padRight(2, '0');
  return int.tryParse('${match[1]}$fraction') ?? 0;
}

String formatPaise(int paise, {String symbol = '₹'}) {
  final absolute = paise.abs();
  final fraction = (absolute % 100).toString().padLeft(2, '0');
  return '${paise < 0 ? '-' : ''}$symbol${absolute ~/ 100}.$fraction';
}

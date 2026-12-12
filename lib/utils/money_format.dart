/// Display formatting for money. Integer paise in, text out: no floating
/// point anywhere. Input parsing ([parsePaise]) and the plain decimal form
/// used to prefill amount fields ([formatPaise]) stay in expense_split.dart;
/// backups store integer paise and never go through this file.
library;

/// Formats [paise] in Indian rupees with Indian digit grouping.
///
/// Whole amounts drop the decimals (`₹7,300`, `₹1,25,000`); amounts with
/// paise keep both digits (`₹10,00,000.50`). Zero is always `₹0`, never
/// signed. Negative amounts start with `-`. With [signed], positive amounts
/// start with `+`.
String formatMoney(int paise, {bool signed = false, String symbol = '₹'}) {
  if (paise == 0) return '${symbol}0';
  final absolute = paise.abs();
  final rupees = _groupIndian(absolute ~/ 100);
  final fraction = absolute % 100;
  final body = fraction == 0
      ? '$symbol$rupees'
      : '$symbol$rupees.${fraction.toString().padLeft(2, '0')}';
  if (paise < 0) return '-$body';
  return signed ? '+$body' : body;
}

/// `1234567` → `12,34,567`: the last three digits, then groups of two.
String _groupIndian(int value) {
  final digits = value.toString();
  if (digits.length <= 3) return digits;
  final head = digits.substring(0, digits.length - 3);
  final tail = digits.substring(digits.length - 3);
  final groups = <String>[];
  for (var end = head.length; end > 0; end -= 2) {
    groups.insert(0, head.substring(end - 2 < 0 ? 0 : end - 2, end));
  }
  return '${groups.join(',')},$tail';
}

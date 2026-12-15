/// Money in integer paise, with no floating point anywhere: parsing what
/// people type ([parsePaise]), checking it ([amountProblem]), the plain form
/// used to prefill fields ([formatPaise]) and display text ([formatMoney]).
/// Backups store integer paise and never go through this file.
library;

/// The largest single transaction: ₹9,99,99,99,999.99.
const maxEntryPaise = 999999999999;

/// The largest whole number JavaScript holds exactly (2^53 - 1). Beyond it the
/// web version would silently round amounts.
const maxSafePaise = 9007199254740991;

/// [a] + [b], or a [FormatException] where the web version would lose paise.
/// Every platform has the same limit, so a backup opens on all of them.
int safeAdd(int a, int b) {
  final sum = a + b;
  if (sum > maxSafePaise || sum < -maxSafePaise) {
    throw const FormatException('These amounts add up to too much to track.');
  }
  return sum;
}

/// Why [paise] cannot be saved as one transaction, or null when it can.
String? amountProblem(int paise) => paise <= 0
    ? 'Enter an amount'
    : paise > maxEntryPaise
    ? 'That is more than ${formatMoney(maxEntryPaise)}'
    : null;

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

final _amountPattern = RegExp(r'^(\d*)(?:\.(\d{0,2}))?$');

/// Parses an amount as typed ("12", "12.5", ".50") into paise; 0 when
/// it is not a valid amount.
int parsePaise(String text) {
  final match = _amountPattern.firstMatch(text.trim());
  if (match == null) return 0;
  final fraction = (match[2] ?? '').padRight(2, '0');
  final value = int.tryParse('${match[1]}$fraction') ?? 0;
  return value >= 0 && value <= maxSafePaise ? value : 0;
}

/// The plain form used to prefill amount fields: "1250.50".
String formatPaise(int paise, {String symbol = '₹'}) {
  final absolute = paise.abs();
  final fraction = (absolute % 100).toString().padLeft(2, '0');
  return '${paise < 0 ? '-' : ''}$symbol${absolute ~/ 100}.$fraction';
}

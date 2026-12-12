/// USD money math in cents (integers) — only for showing "You will get $X"
/// on screen. Real accounting always happens on the server; the rules here
/// mirror the server's money.php. Coin rate: 5,000 coins = $1.00 by default
/// (the live rate comes from server config, see AppSettings).

final RegExp _amountRe = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$');

/// "20", "20.5", "20.50" -> cents (2000, 2050, 2050). Null if invalid.
int? parseUsdCents(String raw) {
  final m = _amountRe.firstMatch(raw.trim());
  if (m == null) return null;
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return int.parse(m.group(1)!) * 100 + int.parse(frac);
}

/// Cents -> "1,234.50"
String centsToStr(int c) {
  final neg = c < 0;
  final a = c.abs();
  final dollars = (a ~/ 100).toString();
  final b = StringBuffer(neg ? '-' : '');
  for (var i = 0; i < dollars.length; i++) {
    if (i > 0 && (dollars.length - i) % 3 == 0) b.write(',');
    b.write(dollars[i]);
  }
  b.write('.');
  b.write((a % 100).toString().padLeft(2, '0'));
  return b.toString();
}

/// Cents -> "$1,234.50" (negative: "-$1.50")
String formatUsd(int cents) =>
    cents < 0 ? '-\$${centsToStr(-cents)}' : '\$${centsToStr(cents)}';

/// Server amount string ("125.50") -> "$125.50". Falls back to "$<raw>"
/// if the server ever sends something unparseable.
String formatUsdString(String raw) {
  final cents = parseUsdCents(raw);
  return cents == null ? '\$$raw' : formatUsd(cents);
}

/// "1.5" (%) -> 150 basis points. 0 if invalid.
int percentToBp(String raw) {
  final m = RegExp(r'^(\d{1,3})(?:\.(\d{1,2}))?$').firstMatch(raw.trim());
  if (m == null) return 0;
  return int.parse(m.group(1)!) * 100 + int.parse((m.group(2) ?? '').padRight(2, '0'));
}

/// Fee — rounded up, like the server.
int feeCents(int amountC, int bp) => (amountC * bp + 9999) ~/ 10000;

/// Coins -> cents (rounded down, like the server's convert.php).
/// coinsPerUsdConvert is how many coins make $1 (default 5,000).
int coinsToCents(int coins, int coinsPerUsdConvert) =>
    coinsPerUsdConvert <= 0 ? 0 : (coins * 100) ~/ coinsPerUsdConvert;

/// Coins actually deducted for that many cents (<= coins requested).
int coinsUsedFor(int cents, int coinsPerUsdConvert) =>
    (cents * coinsPerUsdConvert + 99) ~/ 100;

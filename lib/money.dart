/// টাকার হিসাব পয়সায় (পূর্ণসংখ্যা) — শুধু স্ক্রিনে "পাবেন ৳X" দেখানোর জন্য।
/// আসল হিসাব সবসময় সার্ভারে হয়; এখানের নিয়ম সার্ভারের money.php-র সাথে মিল রাখা।

final RegExp _amountRe = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$');

/// "150", "150.5", "150.50" → পয়সা (15000, 15050, 15050)। ভুল হলে null।
int? parsePaisa(String raw) {
  final m = _amountRe.firstMatch(raw.trim());
  if (m == null) return null;
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return int.parse(m.group(1)!) * 100 + int.parse(frac);
}

/// পয়সা → "1,234.50"
String paisaToStr(int p) {
  final neg = p < 0;
  final a = p.abs();
  final taka = (a ~/ 100).toString();
  final b = StringBuffer(neg ? '-' : '');
  for (var i = 0; i < taka.length; i++) {
    if (i > 0 && (taka.length - i) % 3 == 0) b.write(',');
    b.write(taka[i]);
  }
  b.write('.');
  b.write((a % 100).toString().padLeft(2, '0'));
  return b.toString();
}

/// "1.5" (%) → 150 basis point। ভুল হলে 0।
int percentToBp(String raw) {
  final m = RegExp(r'^(\d{1,3})(?:\.(\d{1,2}))?$').firstMatch(raw.trim());
  if (m == null) return 0;
  return int.parse(m.group(1)!) * 100 + int.parse((m.group(2) ?? '').padRight(2, '0'));
}

/// ফি — সার্ভারের মতো উপরের দিকে গোল
int feePaisa(int amountP, int bp) => (amountP * bp + 9999) ~/ 10000;

/// কয়েন → পয়সা (নিচের দিকে গোল, সার্ভারের convert.php-র মতো)
int coinsToPaisa(int coins, int coinsPerTaka) => coinsPerTaka <= 0 ? 0 : (coins * 100) ~/ coinsPerTaka;

/// ওই পয়সার জন্য আসলে কত কয়েন কাটা হবে (≤ চাওয়া কয়েন)
int coinsUsedFor(int paisa, int coinsPerTaka) => (paisa * coinsPerTaka + 99) ~/ 100;

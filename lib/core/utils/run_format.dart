/// "5:32" (min/km) a partir de segundos por quilômetro; "--" sem dado.
String formatPace(double? secPerKm) {
  if (secPerKm == null || secPerKm.isNaN || secPerKm.isInfinite) return '--';
  final total = secPerKm.round();
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// "42:07" ou "1:05:30".
String formatRunTime(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// "5,20" (vírgula, como no Brasil).
String formatKm(double km) => km.toStringAsFixed(2).replaceAll('.', ',');

/// Lê "5,2" ou "5.2" (km); null se inválido.
double? parseKm(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v == null || v <= 0 || v > 500 ? null : v;
}

/// Lê "42:07", "1:05:30" ou só minutos ("42"); devolve segundos ou null.
int? parseDuration(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  final parts = t.split(':');
  if (parts.length > 3) return null;
  final nums = <int>[];
  for (final p in parts) {
    final n = int.tryParse(p.trim());
    if (n == null || n < 0) return null;
    nums.add(n);
  }
  int secs;
  if (nums.length == 1) {
    secs = nums[0] * 60; // só minutos
  } else if (nums.length == 2) {
    if (nums[1] > 59) return null;
    secs = nums[0] * 60 + nums[1];
  } else {
    if (nums[1] > 59 || nums[2] > 59) return null;
    secs = nums[0] * 3600 + nums[1] * 60 + nums[2];
  }
  return secs > 0 ? secs : null;
}

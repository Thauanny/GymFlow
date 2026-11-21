import 'gemini_errors.dart';

// Leitura do erro 429 do Gemini (mesma lógica do campaign_journal): quanto
// esperar, se o limite é diário e quando volta.

/// "1h2m3.5s", "34s", "2m59.56s", "250ms" → Duration.
Duration? parseDuration(String s) {
  final m = RegExp(
    r'(?:(\d+(?:\.\d+)?)\s*h)?\s*(?:(\d+(?:\.\d+)?)\s*m(?!s))?\s*(?:(\d+(?:\.\d+)?)\s*s)?\s*(?:(\d+)\s*ms)?',
  ).firstMatch(s.trim());
  if (m == null || (m.group(0) ?? '').trim().isEmpty) return null;
  double v(int i) => double.tryParse(m.group(i) ?? '') ?? 0;
  final ms = v(1) * 3600000 + v(2) * 60000 + v(3) * 1000 + v(4);
  return ms <= 0 ? null : Duration(milliseconds: ms.round());
}

/// Próxima meia-noite no horário do Pacífico (EUA), quando o Gemini zera os
/// limites diários. Estimativa: considera o horário de verão dos EUA.
DateTime nextPacificMidnight(DateTime now) {
  final utc = now.toUtc();
  DateTime nthSunday(int year, int month, int n) {
    var d = DateTime.utc(year, month, 1);
    while (d.weekday != DateTime.sunday) {
      d = d.add(const Duration(days: 1));
    }
    return d.add(Duration(days: 7 * (n - 1)));
  }

  final dstStart = nthSunday(utc.year, 3, 2).add(const Duration(hours: 10));
  final dstEnd = nthSunday(utc.year, 11, 1).add(const Duration(hours: 9));
  final offset = (utc.isAfter(dstStart) && utc.isBefore(dstEnd)) ? -7 : -8;
  final local = utc.add(Duration(hours: offset));
  final midnightLocal = DateTime.utc(local.year, local.month, local.day + 1);
  return midnightLocal.subtract(Duration(hours: offset)).toLocal();
}

/// Tempo de espera informado pelo Gemini (cabeçalho ou `retryDelay`).
Duration? quotaWait(GeminiHttpException e) {
  final ra = e.retryAfter;
  if (ra != null) {
    final secs = double.tryParse(ra.trim());
    if (secs != null) return Duration(milliseconds: (secs * 1000).round());
  }
  final m = RegExp(r'"retryDelay"\s*:\s*"([^"]+)"').firstMatch(e.body);
  if (m != null) return parseDuration(m.group(1)!);
  final t = RegExp(
    r'(?:try again|retry)\s+in\s+([0-9hms.\s]+)',
    caseSensitive: false,
  ).firstMatch(e.body);
  return t == null ? null : parseDuration(t.group(1)!.trim());
}

bool isDailyQuota(String body) {
  final l = body.toLowerCase();
  return l.contains('perday') ||
      l.contains('per day') ||
      l.contains('daily') ||
      l.contains('requests per day');
}

/// Limite POR MINUTO: quanto esperar antes de tentar de novo. Nulo se não é
/// 429, se é diário ou se a espera é longa demais (> 90 s).
Duration? shortRateLimitWait(GeminiHttpException e) {
  if (e.status != 429 || isDailyQuota(e.body)) return null;
  final w = quotaWait(e) ?? const Duration(seconds: 20);
  return w > const Duration(seconds: 90) ? null : w;
}

/// Quando o modelo que deu 429 deve voltar a ter cota.
DateTime quotaResetAt(GeminiHttpException e, DateTime now) {
  final w = quotaWait(e);
  if (w != null) return now.add(w);
  if (isDailyQuota(e.body)) return nextPacificMidnight(now);
  return now.add(const Duration(minutes: 15));
}

String _hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Texto para o usuário: o que aconteceu e quando volta.
String quotaMessage(DateTime? resetAt, {required bool daily, DateTime? now}) {
  final t = now ?? DateTime.now();
  final b = StringBuffer(
    'Limite grátis do Gemini atingido${daily ? ' (limite diário)' : ''}.',
  );
  if (resetAt != null) {
    final sameDay = resetAt.day == t.day && resetAt.month == t.month;
    b.write(' Deve liberar ${sameDay ? 'às' : 'amanhã às'} ${_hhmm(resetAt)}.');
  }
  b.write(' Enquanto isso, o treino é montado pelas regras do app.');
  return b.toString();
}

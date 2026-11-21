import 'gemini_errors.dart';
import 'quota.dart';

/// Espera injetável (os testes não precisam esperar de verdade).
typedef Sleeper = Future<void> Function(Duration);

Future<void> realSleep(Duration d) => Future<void>.delayed(d);

/// Executa [f] com novas tentativas:
/// - 429 por minuto: espera o tempo que o Gemini informar (até 4 vezes);
/// - 500/503/504 e quedas de rede: "exponential backoff" (2 s, 5 s, 10 s).
/// Qualquer outro erro (inclusive 429 diário) sobe na hora.
Future<T> retrying<T>(
  Future<T> Function() f, {
  List<Duration> delays = const [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ],
  Sleeper sleep = realSleep,
  void Function(String msg)? log,
}) async {
  var rateWaits = 0;
  for (var i = 0; ;) {
    try {
      return await f();
    } on GeminiHttpException catch (e) {
      if (e.status == 429 && rateWaits < 4) {
        final w = shortRateLimitWait(e);
        if (w != null) {
          rateWaits++;
          log?.call(
            'Limite por minuto do Gemini: aguardando ${w.inSeconds + 1}s...',
          );
          await sleep(w + const Duration(seconds: 1));
          continue;
        }
      }
      if (!e.transient || i >= delays.length) rethrow;
      log?.call(
        'Gemini instável (${e.status ?? 'sem resposta'}). '
        'Nova tentativa ${i + 1}/${delays.length}...',
      );
      await sleep(delays[i]);
      i++;
    }
  }
}

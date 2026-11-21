import 'gemini_errors.dart';
import 'quota.dart';

/// Modelos que bateram no limite (ou não existem para a chave) e até quando
/// ficam de fora.
class ModelChain {
  static final _out = <String, DateTime>{};

  static bool isOut(String model, DateTime now) {
    final until = _out[model];
    if (until == null) return false;
    if (now.isAfter(until)) {
      _out.remove(model);
      return false;
    }
    return true;
  }

  static DateTime? outUntil(String model) => _out[model];
  static void mark(String model, DateTime until) => _out[model] = until;
  static void reset() => _out.clear();
}

/// Executa [call] com o primeiro modelo de [models]; se ele bater no LIMITE
/// (429 que não se resolve esperando), passa para o próximo — no plano grátis
/// cada modelo tem cota própria. O que estourou fica de fora até a cota
/// voltar, então as próximas chamadas já vão direto para o que funciona.
///
/// [more] carrega mais modelos (lista da conta) só se os primeiros falharem.
/// Se todos estiverem no limite, lança [GeminiQuotaException].
Future<T> withModelChain<T>({
  required List<String> models,
  Future<List<String>> Function()? more,
  required Future<T> Function(String model) call,
  void Function(String msg)? log,
  int maxModels = 6,
  DateTime Function() clock = DateTime.now,
}) async {
  final tried = <String>{};
  var queue = [...models];
  var loaded = more == null;
  GeminiHttpException? lastQuota, lastErr;
  while (tried.length < maxModels) {
    final next = queue
        .where((m) => !tried.contains(m) && !ModelChain.isOut(m, clock()))
        .firstOrNull;
    if (next == null) {
      if (loaded) break;
      loaded = true;
      try {
        queue = [
          ...queue,
          for (final m in await more!())
            if (!queue.contains(m)) m,
        ];
      } catch (_) {}
      continue;
    }
    tried.add(next);
    try {
      if (next != models.first) log?.call('Usando o modelo $next.');
      return await call(next);
    } on GeminiHttpException catch (e) {
      if (e.status == 429) {
        lastQuota = e;
        ModelChain.mark(next, quotaResetAt(e, clock()));
        log?.call('Modelo $next no limite; tentando o próximo...');
        continue;
      }
      if (e.status == 404) {
        // modelo não existe para esta chave: fora por um dia
        ModelChain.mark(next, clock().add(const Duration(days: 1)));
        lastErr = e;
        continue;
      }
      if (e.transient) {
        // instabilidade passa: só pula NESTA chamada
        lastErr = e;
        continue;
      }
      rethrow;
    }
  }
  final waits = [
    for (final m in queue) ModelChain.outUntil(m),
  ].whereType<DateTime>().toList()..sort();
  if (lastQuota != null || (lastErr == null && waits.isNotEmpty)) {
    final daily = lastQuota == null || isDailyQuota(lastQuota.body);
    final reset = waits.firstOrNull;
    throw GeminiQuotaException(
      quotaMessage(reset, daily: daily, now: clock()),
      resetAt: reset,
      daily: daily,
    );
  }
  if (lastErr != null) throw lastErr;
  throw const GeminiException('Nenhum modelo do Gemini disponível.');
}

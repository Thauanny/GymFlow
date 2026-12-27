import '../../models/volley.dart';

/// Regras de pontuação do vôlei, em Dart puro (com testes).
///
/// No jogo oficial o set só acaba com 2 pontos de diferença: 25x24 continua,
/// 26x24 encerra. Como muita pelada joga sem isso, a regra é configurável
/// ([SetEndRule]).
class VolleyRules {
  const VolleyRules._();

  /// O set acabou com este placar?
  static bool setIsOver(
    int a,
    int b, {
    required int target,
    required SetEndRule rule,
    required int cap,
  }) {
    final high = a > b ? a : b;
    final diff = (a - b).abs();
    if (high < target) return false;
    return switch (rule) {
      SetEndRule.direct => true,
      SetEndRule.advantage => diff >= 2,
      // o teto encerra na raça: 29x29 → quem fizer 30 leva
      SetEndRule.cappedAdvantage => diff >= 2 || high >= cap,
    };
  }

  /// Faltam quantos pontos para [a] fechar o set (null se já acabou).
  /// Com a regra da diferença de 2, um placar apertado devolve 1: é sempre
  /// "mais um ponto" até abrir vantagem.
  static int? pointsToClose(
    int a,
    int b, {
    required int target,
    required SetEndRule rule,
    required int cap,
  }) {
    if (setIsOver(a, b, target: target, rule: rule, cap: cap)) return null;
    final byTarget = target - a;
    return switch (rule) {
      SetEndRule.direct => byTarget,
      _ => () {
        final byDiff = b + 2 - a;
        final need = byTarget > byDiff ? byTarget : byDiff;
        if (rule == SetEndRule.cappedAdvantage) {
          final byCap = cap - a;
          return need < byCap ? need : byCap;
        }
        return need;
      }(),
    };
  }

  /// Ponto de set: alguém fecha no próximo ponto.
  static bool isSetPoint(
    int a,
    int b, {
    required int target,
    required SetEndRule rule,
    required int cap,
  }) {
    final toA = pointsToClose(a, b, target: target, rule: rule, cap: cap);
    final toB = pointsToClose(b, a, target: target, rule: rule, cap: cap);
    return toA == 1 || toB == 1;
  }

  /// Hora de trocar de lado? A troca acontece a cada [every] pontos somados
  /// (0 = a modalidade não troca de lado nesse set).
  static bool switchesSidesAt(int total, {required int every}) =>
      every > 0 && total > 0 && total % every == 0;

  /// A cada quantos pontos somados se troca de lado no set [number].
  static int switchEveryFor(MatchConfig config, int number) =>
      config.isDecisive(number) ? config.decisiveSwitchAt : config.switchEvery;

  /// Quem saca: quem fez o último ponto; no começo do set, quem abriu a
  /// partida ([firstServe]). Null quando ninguém foi definido.
  static String? serving(VolleySet set, {String? firstServe}) =>
      set.lastScorer ?? firstServe;

  /// Vencedor da partida pelos sets ganhos (null se ainda está em aberto).
  static String? matchWinner(VolleyMatch match) {
    final need = match.config.setsToWin;
    if (match.setsWonBy(match.teamAId) >= need) return match.teamAId;
    if (match.setsWonBy(match.teamBId) >= need) return match.teamBId;
    return null;
  }

  /// Time que lidera a partida agora (sets ganhos e, no empate, pontos
  /// somados). Null em empate total — serve para encerrar antes do fim
  /// dando a vitória a quem lidera.
  static String? leader(VolleyMatch match) {
    final a = match.teamAId, b = match.teamBId;
    final setsA = match.setsWonBy(a), setsB = match.setsWonBy(b);
    if (setsA != setsB) return setsA > setsB ? a : b;
    final ptsA = match.pointsOf(a), ptsB = match.pointsOf(b);
    if (ptsA != ptsB) return ptsA > ptsB ? a : b;
    return null;
  }
}

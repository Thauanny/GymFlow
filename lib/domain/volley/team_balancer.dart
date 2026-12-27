import 'dart:math';

/// Jogador no sorteio: identificador (nunca o nome) e peso do nível.
typedef DrawPlayer = ({String id, int weight});

/// Times sorteados e quem ficou de fora (reservas em rodízio).
class DrawResult {
  final List<List<String>> teams;
  final List<String> reserves;
  const DrawResult(this.teams, this.reserves);
}

/// Monta times equilibrados: ordena por peso, distribui em "cobrinha"
/// (A-B-C, C-B-A) e testa trocas até diminuir a diferença entre os times.
///
/// O sorteio dentro do mesmo nível é aleatório, para os times variarem de uma
/// pelada para outra. Com times de tamanhos diferentes a comparação usa a
/// média, não a soma.
class TeamBalancer {
  final Random _rnd;
  const TeamBalancer([Random? random]) : _rnd = random ?? const _SystemRandom();

  /// Sorteia [teamCount] times de até [teamSize] jogadores.
  ///
  /// Com [incomplete], o último time pode ficar com menos gente e ninguém
  /// vira reserva; sem isso, quem sobra fica de fora (rodízio) e é escolhido
  /// por sorteio, não pelo nível.
  DrawResult draw({
    required List<DrawPlayer> players,
    required int teamSize,
    required int teamCount,
    bool incomplete = false,
  }) {
    if (teamCount < 1 || players.isEmpty) {
      return DrawResult(const [], [for (final p in players) p.id]);
    }
    final pool = [...players]..shuffle(_rnd);
    var playing = pool;
    var reserves = <String>[];
    if (!incomplete) {
      final fit = teamCount * teamSize;
      if (pool.length > fit) {
        playing = pool.take(fit).toList();
        reserves = [for (final p in pool.skip(fit)) p.id];
      }
    }
    // Mais forte primeiro; o embaralhamento acima desempata o mesmo nível.
    playing.sort((a, b) => b.weight.compareTo(a.weight));
    final teams = _snake(playing, teamCount, teamSize);
    final weights = {for (final p in players) p.id: p.weight};
    _improve(teams, weights);
    return DrawResult(teams, reserves);
  }

  /// Distribuição em cobrinha: a primeira volta A-B-C, a seguinte C-B-A.
  List<List<String>> _snake(
    List<DrawPlayer> ordered,
    int teamCount,
    int teamSize,
  ) {
    final teams = [for (var i = 0; i < teamCount; i++) <String>[]];
    var i = 0;
    for (final p in ordered) {
      final round = i ~/ teamCount;
      final pos = i % teamCount;
      final team = round.isEven ? pos : teamCount - 1 - pos;
      // time cheio (acontece quando um time pode ficar incompleto): próximo
      final target = teams[team].length < teamSize
          ? team
          : teams.indexWhere((t) => t.length < teamSize);
      if (target < 0) break;
      teams[target].add(p.id);
      i++;
    }
    return teams;
  }

  /// Troca jogadores entre os times enquanto isso aproximar as médias.
  void _improve(List<List<String>> teams, Map<String, int> weights) {
    if (teams.length < 2) return;
    double cost() => spread(teams, weights);
    for (var pass = 0; pass < 40; pass++) {
      var improved = false;
      for (var i = 0; i < teams.length; i++) {
        for (var j = i + 1; j < teams.length; j++) {
          for (var a = 0; a < teams[i].length; a++) {
            for (var b = 0; b < teams[j].length; b++) {
              if (weights[teams[i][a]] == weights[teams[j][b]]) continue;
              final before = cost();
              final tmp = teams[i][a];
              teams[i][a] = teams[j][b];
              teams[j][b] = tmp;
              if (cost() < before - 1e-9) {
                improved = true;
              } else {
                // desfaz a troca
                final back = teams[i][a];
                teams[i][a] = teams[j][b];
                teams[j][b] = back;
              }
            }
          }
        }
      }
      if (!improved) return;
    }
  }

  /// Diferença entre o time mais forte e o mais fraco (pela média).
  static double spread(List<List<String>> teams, Map<String, int> weights) {
    final means = [for (final t in teams) average(t, weights)];
    if (means.isEmpty) return 0;
    return means.reduce(max) - means.reduce(min);
  }

  /// Soma dos níveis do time (a "força" mostrada na tela).
  static int strength(List<String> team, Map<String, int> weights) =>
      team.fold(0, (a, id) => a + (weights[id] ?? 0));

  /// Média dos níveis (usada quando os times têm tamanhos diferentes).
  static double average(List<String> team, Map<String, int> weights) =>
      team.isEmpty ? 0 : strength(team, weights) / team.length;
}

/// `Random()` não é constante; este embrulho deixa o construtor const.
class _SystemRandom implements Random {
  const _SystemRandom();
  static final _r = Random();
  @override
  bool nextBool() => _r.nextBool();
  @override
  double nextDouble() => _r.nextDouble();
  @override
  int nextInt(int max) => _r.nextInt(max);
}

import '../../models/volley.dart';

/// Campanha de um time no dia.
class TeamStanding {
  final String teamId;
  final int played, wins, losses;
  final int setsWon, setsLost;
  final int pointsFor, pointsAgainst;

  const TeamStanding({
    required this.teamId,
    this.played = 0,
    this.wins = 0,
    this.losses = 0,
    this.setsWon = 0,
    this.setsLost = 0,
    this.pointsFor = 0,
    this.pointsAgainst = 0,
  });

  int get setDiff => setsWon - setsLost;
  int get pointDiff => pointsFor - pointsAgainst;

  /// Aproveitamento (0 a 1) nas partidas jogadas.
  double get winRate => played == 0 ? 0 : wins / played;
}

/// Campanha de um jogador, somando todas as peladas.
class PlayerStanding {
  final String playerId;
  final String name;

  /// Peladas em que esteve presente.
  final int peladas;
  final int matches, wins, losses;
  final DateTime? lastSeen;

  const PlayerStanding({
    required this.playerId,
    required this.name,
    this.peladas = 0,
    this.matches = 0,
    this.wins = 0,
    this.losses = 0,
    this.lastSeen,
  });

  double get winRate => matches == 0 ? 0 : wins / matches;
}

/// Como foi uma pelada para um jogador.
class PeladaLine {
  final Pelada pelada;
  final String teamName;
  final int wins, losses;
  const PeladaLine({
    required this.pelada,
    required this.teamName,
    required this.wins,
    required this.losses,
  });
}

/// Rankings da pelada (times) e do jogador (presenças e vitórias).
class VolleyRanking {
  const VolleyRanking._();

  /// Ranking dos times do dia: vitórias, saldo de sets, saldo de pontos e,
  /// no empate, o confronto direto.
  static List<TeamStanding> ofDay(Pelada pelada) {
    final table = <String, TeamStanding>{
      for (final t in pelada.teams) t.id: TeamStanding(teamId: t.id),
    };
    for (final m in pelada.playedMatches) {
      for (final id in [m.teamAId, m.teamBId]) {
        final other = id == m.teamAId ? m.teamBId : m.teamAId;
        final cur = table[id];
        if (cur == null) continue; // time refeito depois da partida
        final won = m.winnerTeamId == id;
        table[id] = TeamStanding(
          teamId: id,
          played: cur.played + 1,
          wins: cur.wins + (won ? 1 : 0),
          losses: cur.losses + (won ? 0 : 1),
          setsWon: cur.setsWon + m.setsWonBy(id),
          setsLost: cur.setsLost + m.setsWonBy(other),
          pointsFor: cur.pointsFor + m.pointsOf(id),
          pointsAgainst: cur.pointsAgainst + m.pointsOf(other),
        );
      }
    }
    final list = table.values.toList();
    list.sort((a, b) {
      final byWins = b.wins.compareTo(a.wins);
      if (byWins != 0) return byWins;
      final bySets = b.setDiff.compareTo(a.setDiff);
      if (bySets != 0) return bySets;
      final byPoints = b.pointDiff.compareTo(a.pointDiff);
      if (byPoints != 0) return byPoints;
      final head = headToHead(pelada, a.teamId, b.teamId);
      if (head != 0) return head;
      // último critério estável: o nome do time, para a lista não dançar
      return pelada.teamName(a.teamId).compareTo(pelada.teamName(b.teamId));
    });
    return list;
  }

  /// Confronto direto: -1 se [a] venceu mais, 1 se [b] venceu mais, 0 no
  /// empate (o sinal segue a ordenação: menor vem primeiro).
  static int headToHead(Pelada pelada, String a, String b) {
    var wa = 0, wb = 0;
    for (final m in pelada.playedMatches) {
      final pair = {m.teamAId, m.teamBId};
      if (!pair.containsAll({a, b})) continue;
      if (m.winnerTeamId == a) wa++;
      if (m.winnerTeamId == b) wb++;
    }
    return wb.compareTo(wa);
  }

  /// Fila de quem joga: o campeão fica e entra o próximo time que está de
  /// fora, na ordem do ranking do dia (quem está há mais tempo parado).
  ///
  /// Devolve null quando não há um terceiro time para entrar.
  static String? nextChallenger(Pelada pelada, {required String stayingTeam}) {
    final ids = [for (final t in pelada.teams) t.id];
    if (ids.length < 3) {
      return ids.where((id) => id != stayingTeam).firstOrNull;
    }
    // quantas partidas atrás cada time jogou pela última vez
    final lastPlayed = <String, int>{};
    final played = pelada.playedMatches;
    for (var i = 0; i < played.length; i++) {
      lastPlayed[played[i].teamAId] = i;
      lastPlayed[played[i].teamBId] = i;
    }
    final waiting = [
      for (final id in ids)
        if (id != stayingTeam) id,
    ]..sort((a, b) => (lastPlayed[a] ?? -1).compareTo(lastPlayed[b] ?? -1));
    return waiting.firstOrNull;
  }

  /// Ranking individual: presenças, vitórias e aproveitamento ao longo das
  /// peladas (os times mudam todo dia, o jogador continua o mesmo).
  static List<PlayerStanding> ofPlayers(List<Pelada> peladas) {
    final table = <String, PlayerStanding>{};
    for (final pelada in peladas) {
      for (final part in pelada.present) {
        final teamOf = pelada.teams
            .where((t) => t.playerIds.contains(part.playerId))
            .firstOrNull;
        var wins = 0, losses = 0;
        if (teamOf != null) {
          for (final m in pelada.playedMatches) {
            if (m.teamAId != teamOf.id && m.teamBId != teamOf.id) continue;
            if (m.winnerTeamId == teamOf.id) {
              wins++;
            } else if (m.winnerTeamId != null) {
              losses++;
            }
          }
        }
        final cur = table[part.playerId];
        final last = cur?.lastSeen;
        table[part.playerId] = PlayerStanding(
          playerId: part.playerId,
          // o nome mais recente, mesmo que o registro tenha sido renomeado
          name: last == null || pelada.date.isAfter(last)
              ? part.name
              : cur!.name,
          peladas: (cur?.peladas ?? 0) + 1,
          matches: (cur?.matches ?? 0) + wins + losses,
          wins: (cur?.wins ?? 0) + wins,
          losses: (cur?.losses ?? 0) + losses,
          lastSeen: last == null || pelada.date.isAfter(last)
              ? pelada.date
              : last,
        );
      }
    }
    final list = table.values.toList();
    list.sort((a, b) {
      final byWins = b.wins.compareTo(a.wins);
      if (byWins != 0) return byWins;
      final byRate = b.winRate.compareTo(a.winRate);
      if (byRate != 0) return byRate;
      final byPeladas = b.peladas.compareTo(a.peladas);
      if (byPeladas != 0) return byPeladas;
      return a.name.compareTo(b.name);
    });
    return list;
  }

  /// Campanha do jogador em cada pelada em que esteve presente, na ordem em
  /// que as peladas vêm. Serve para a ficha dele e para o convite.
  static List<PeladaLine> byPelada(List<Pelada> peladas, String playerId) {
    final lines = <PeladaLine>[];
    for (final pelada in peladas) {
      final part = pelada.participant(playerId);
      if (part == null || !part.present) continue;
      final team = pelada.teams
          .where((t) => t.playerIds.contains(playerId))
          .firstOrNull;
      var wins = 0, losses = 0;
      if (team != null) {
        for (final m in pelada.playedMatches) {
          if (m.teamAId != team.id && m.teamBId != team.id) continue;
          if (m.winnerTeamId == team.id) {
            wins++;
          } else if (m.winnerTeamId != null) {
            losses++;
          }
        }
      }
      lines.add(
        PeladaLine(
          pelada: pelada,
          teamName: team?.name ?? '',
          wins: wins,
          losses: losses,
        ),
      );
    }
    return lines;
  }

  /// Campanha de um jogador só (null se ele nunca apareceu).
  static PlayerStanding? ofPlayer(List<Pelada> peladas, String playerId) =>
      ofPlayers(peladas).where((s) => s.playerId == playerId).firstOrNull;
}

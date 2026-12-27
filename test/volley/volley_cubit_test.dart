import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/data/storage/key_value_store.dart';
import 'package:gymflow/domain/volley/team_balancer.dart';
import 'package:gymflow/domain/volley/volley_ranking.dart';
import 'package:gymflow/models/volley.dart';
import 'package:gymflow/state/volley_cubit.dart';

/// Cubit com sorteio previsível (os testes conferem números, não a sorte).
({VolleyCubit cubit, MemoryStore store}) _cubit() {
  final store = MemoryStore();
  final random = Random(3);
  return (
    cubit: VolleyCubit(
      store,
      balancer: TeamBalancer(random),
      random: random,
      now: () => DateTime(2026, 12, 27, 10),
    ),
    store: store,
  );
}

/// Pelada com [count] presentes de nível intermediário.
Pelada _pelada(VolleyCubit c, {int count = 12, int teamSize = 4}) {
  final pelada = c.createPelada(
    date: DateTime(2026, 12, 27),
    place: 'Praia',
    mode: VolleyMode.areia,
    teamSize: teamSize,
  );
  final ids = [
    for (var i = 0; i < count; i++) c.addPlayer('Jogador $i').id,
  ];
  c.addParticipants(pelada.id, ids);
  return c.state.pelada(pelada.id)!;
}

/// Marca pontos até [team] fechar o set de [target] pontos.
void _win(VolleyCubit c, String peladaId, String matchId, String team, int target) {
  for (var i = 0; i < target; i++) {
    c.addPoint(peladaId, matchId, team);
  }
}

void main() {
  group('cadastro de jogadores', () {
    test('dois "João" são registros diferentes e não se misturam', () {
      final d = _cubit();
      final a = d.cubit.addPlayer('João');
      final b = d.cubit.addPlayer('João');
      expect(a.id, isNot(b.id));
      expect(d.cubit.state.byName('João'), hasLength(2));
    });

    test('colar lista reaproveita quem já existe, e cria outro se pedir', () {
      final d = _cubit();
      d.cubit.addPlayer('Maria');
      final first = d.cubit.importNames(['Maria', 'Pedro']);
      expect(first.added.map((p) => p.name), ['Pedro']);
      expect(first.reused.map((p) => p.name), ['Maria']);

      final second = d.cubit.importNames(['Maria'], asNew: {'Maria'});
      expect(second.added, hasLength(1));
      expect(d.cubit.state.byName('Maria'), hasLength(2));
    });

    test('apagar o jogador tira ele das peladas também', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 4);
      d.cubit.generateTeams(pelada.id);
      final id = d.cubit.state.roster.first.id;
      d.cubit.deletePlayer(id);
      final after = d.cubit.state.pelada(pelada.id)!;
      expect(after.participant(id), isNull);
      expect(after.teams.expand((t) => t.playerIds), isNot(contains(id)));
    });
  });

  group('pelada e times', () {
    test('conta times e reservas pelos presentes', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 14);
      expect(pelada.present, hasLength(14));
      expect(pelada.teamCount, 3); // 14 no 4x4: 3 times e 2 reservas

      d.cubit.generateTeams(pelada.id);
      final after = d.cubit.state.pelada(pelada.id)!;
      expect(after.teams, hasLength(3));
      expect(after.reserves, hasLength(2));
      expect(after.teams.map((t) => t.name).toSet(), hasLength(3));
    });

    test('só os presentes entram no sorteio', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 9);
      final faltou = pelada.participants.first.playerId;
      d.cubit.togglePresence(pelada.id, faltou, false);
      d.cubit.generateTeams(pelada.id);
      final after = d.cubit.state.pelada(pelada.id)!;
      expect(after.teams, hasLength(2));
      expect(
        [...after.teams.expand((t) => t.playerIds), ...after.reserves],
        isNot(contains(faltou)),
      );
    });

    test('time incompleto aproveita todo mundo', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 10);
      d.cubit.setReserveMode(pelada.id, ReserveMode.incomplete);
      d.cubit.generateTeams(pelada.id);
      final after = d.cubit.state.pelada(pelada.id)!;
      expect(after.reserves, isEmpty);
      expect(after.teams.expand((t) => t.playerIds).length, 10);
    });

    test('nível do dia não mexe no cadastro', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 4);
      final id = pelada.participants.first.playerId;
      d.cubit.setDayLevel(pelada.id, id, VolleyLevel.profissional);
      expect(
        d.cubit.state.pelada(pelada.id)!.participant(id)!.level,
        VolleyLevel.profissional,
      );
      expect(d.cubit.state.player(id)!.level, VolleyLevel.intermediario);
    });

    test('troca manual não refaz o sorteio', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 9);
      d.cubit.generateTeams(pelada.id);
      var after = d.cubit.state.pelada(pelada.id)!;
      final titular = after.teams.first.playerIds.first;
      final reserva = after.reserves.single;

      d.cubit.swapPlayers(pelada.id, titular, reserva);
      after = d.cubit.state.pelada(pelada.id)!;
      expect(after.teams.first.playerIds, contains(reserva));
      expect(after.reserves, [titular]);

      d.cubit.movePlayer(pelada.id, reserva, null);
      after = d.cubit.state.pelada(pelada.id)!;
      expect(after.reserves, contains(reserva));
      expect(after.teams.expand((t) => t.playerIds), isNot(contains(reserva)));
    });
  });

  group('placar', () {
    test('ponto a ponto, set fechado sozinho e vitória', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final match = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
      )!;

      d.cubit.addPoint(pelada.id, match.id, teams[0].id);
      d.cubit.addPoint(pelada.id, match.id, teams[1].id);
      var live = d.cubit.state.pelada(pelada.id)!.liveMatch!;
      expect(live.openSet!.scoreOf(teams[0].id), 1);
      expect(live.openSet!.points, hasLength(2));

      _win(d.cubit, pelada.id, match.id, teams[0].id, 20);
      final done = d.cubit.state
          .pelada(pelada.id)!
          .matches
          .firstWhere((m) => m.id == match.id);
      expect(done.status, MatchStatus.done);
      expect(done.winnerTeamId, teams[0].id);
      expect(done.sets.single.scoreOf(teams[0].id), 21);
      live = done;
      expect(d.cubit.state.pelada(pelada.id)!.liveMatch, isNull);
    });

    test('desfazer volta o ponto e reabre a partida encerrada', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final match = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
        config: const MatchConfig(sets: 1, pointsPerSet: 3),
      )!;

      _win(d.cubit, pelada.id, match.id, teams[0].id, 3);
      expect(
        d.cubit.state.pelada(pelada.id)!.matches.single.status,
        MatchStatus.done,
      );

      d.cubit.undoPoint(pelada.id, match.id);
      final back = d.cubit.state.pelada(pelada.id)!.matches.single;
      expect(back.status, MatchStatus.live);
      expect(back.winnerTeamId, isNull);
      expect(back.openSet!.scoreOf(teams[0].id), 2);
      expect(back.openSet!.closed, isFalse);
    });

    test('melhor de 3: cada set fechado abre o próximo', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final match = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
        config: const MatchConfig(sets: 3, pointsPerSet: 3, decisivePoints: 2),
      )!;

      _win(d.cubit, pelada.id, match.id, teams[0].id, 3);
      var live = d.cubit.state.pelada(pelada.id)!.liveMatch!;
      expect(live.sets, hasLength(2));
      expect(live.setsWonBy(teams[0].id), 1);

      _win(d.cubit, pelada.id, match.id, teams[1].id, 3);
      live = d.cubit.state.pelada(pelada.id)!.liveMatch!;
      expect(live.sets, hasLength(3)); // empatou: vai para o decisivo
      expect(live.sets.last.number, 3);

      _win(d.cubit, pelada.id, match.id, teams[0].id, 2);
      final done = d.cubit.state.pelada(pelada.id)!.matches.single;
      expect(done.winnerTeamId, teams[0].id);
      expect(done.setScore, '2 x 1');
    });

    test('confirmação manual: o set só fecha quando o organizador manda', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final match = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
        config: const MatchConfig(
          sets: 1,
          pointsPerSet: 3,
          autoEndSet: false,
        ),
      )!;

      _win(d.cubit, pelada.id, match.id, teams[0].id, 4);
      var live = d.cubit.state.pelada(pelada.id)!.liveMatch!;
      expect(live.openSet!.scoreOf(teams[0].id), 4); // seguiu marcando
      expect(live.status, MatchStatus.live);

      d.cubit.confirmSet(pelada.id, match.id);
      final done = d.cubit.state.pelada(pelada.id)!.matches.single;
      expect(done.status, MatchStatus.done);
      expect(done.winnerTeamId, teams[0].id);
    });

    test('encerrar antes do fim: W.O., líder e descartar', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;

      final wo = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
      )!;
      d.cubit.addPoint(pelada.id, wo.id, teams[1].id);
      d.cubit.endMatchEarly(
        pelada.id,
        wo.id,
        EndEarly.wo,
        winnerTeamId: teams[0].id,
      );
      var match = d.cubit.state.pelada(pelada.id)!.matches.single;
      expect(match.status, MatchStatus.wo);
      expect(match.winnerTeamId, teams[0].id);

      final leader = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
      )!;
      _win(d.cubit, pelada.id, leader.id, teams[1].id, 5);
      d.cubit.endMatchEarly(pelada.id, leader.id, EndEarly.leader);
      match = d.cubit.state
          .pelada(pelada.id)!
          .matches
          .firstWhere((m) => m.id == leader.id);
      expect(match.status, MatchStatus.done);
      expect(match.winnerTeamId, teams[1].id);

      final trash = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
      )!;
      d.cubit.endMatchEarly(pelada.id, trash.id, EndEarly.discard);
      expect(
        d.cubit.state.pelada(pelada.id)!.matches.map((m) => m.id),
        isNot(contains(trash.id)),
      );
    });

    test('uma partida de cada vez', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 12);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final first = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
      )!;
      final second = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[2].id,
      );
      expect(second!.id, first.id);
      expect(d.cubit.state.pelada(pelada.id)!.matches, hasLength(1));
    });
  });

  group('rankings', () {
    test('ranking do dia ordena por vitórias e saldos', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 12);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;

      void play(String winner, String loser, {int by = 21}) {
        final m = d.cubit.startMatch(
          pelada.id,
          teamAId: winner,
          teamBId: loser,
        )!;
        _win(d.cubit, pelada.id, m.id, winner, by);
      }

      play(teams[0].id, teams[1].id);
      play(teams[0].id, teams[2].id);
      play(teams[1].id, teams[2].id);

      final table = VolleyRanking.ofDay(d.cubit.state.pelada(pelada.id)!);
      expect(table.map((t) => t.teamId).toList(), [
        teams[0].id,
        teams[1].id,
        teams[2].id,
      ]);
      expect(table.first.wins, 2);
      expect(table.first.setDiff, 2);
      expect(table.last.wins, 0);
    });

    test('confronto direto desempata', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final m = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
        config: const MatchConfig(sets: 1, pointsPerSet: 2),
      )!;
      _win(d.cubit, pelada.id, m.id, teams[1].id, 2);

      final after = d.cubit.state.pelada(pelada.id)!;
      expect(VolleyRanking.headToHead(after, teams[1].id, teams[0].id), -1);
      expect(VolleyRanking.ofDay(after).first.teamId, teams[1].id);
    });

    test('"quem ganha fica": entra quem está parado há mais tempo', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 12);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final m = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
        config: const MatchConfig(sets: 1, pointsPerSet: 2),
      )!;
      _win(d.cubit, pelada.id, m.id, teams[0].id, 2);
      expect(d.cubit.nextChallenger(pelada.id, teams[0].id), teams[2].id);
    });

    test('ranking individual soma presenças e vitórias entre peladas', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final after = d.cubit.state.pelada(pelada.id)!;
      final teams = after.teams;
      final m = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
        config: const MatchConfig(sets: 1, pointsPerSet: 2),
      )!;
      _win(d.cubit, pelada.id, m.id, teams[0].id, 2);

      final winner = teams[0].playerIds.first;
      final standing = d.cubit.state.playerRanking.firstWhere(
        (s) => s.playerId == winner,
      );
      expect(standing.peladas, 1);
      expect(standing.wins, 1);
      expect(standing.winRate, 1);
      expect(d.cubit.state.playerRanking.last.wins, 0);
    });
  });

  group('armazenamento', () {
    test('tudo volta igual depois de recarregar', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 8);
      d.cubit.generateTeams(pelada.id);
      final teams = d.cubit.state.pelada(pelada.id)!.teams;
      final m = d.cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
      )!;
      d.cubit.addPoint(pelada.id, m.id, teams[0].id);
      d.cubit.addPoint(pelada.id, m.id, teams[1].id);
      d.cubit.addPoint(pelada.id, m.id, teams[0].id);

      // outro cubit lendo o mesmo armazenamento: a partida continua
      final fresh = VolleyCubit(d.store)..load();
      final live = fresh.state.pelada(pelada.id)!.liveMatch!;
      expect(fresh.state.players, hasLength(8));
      expect(live.openSet!.scoreOf(teams[0].id), 2);
      expect(live.openSet!.scoreOf(teams[1].id), 1);
      expect(live.openSet!.points, hasLength(3));
      expect(fresh.state.pelada(pelada.id)!.teams.first.name, teams.first.name);
    });

    test('encerrar e reabrir a pelada', () {
      final d = _cubit();
      final pelada = _pelada(d.cubit, count: 4);
      d.cubit.finishPelada(pelada.id);
      expect(d.cubit.state.openPelada, isNull);
      expect(d.cubit.state.pelada(pelada.id)!.status, PeladaStatus.done);
      d.cubit.reopenPelada(pelada.id);
      expect(d.cubit.state.openPelada!.id, pelada.id);
    });
  });
}

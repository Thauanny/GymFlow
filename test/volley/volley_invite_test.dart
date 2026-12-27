import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/data/storage/key_value_store.dart';
import 'package:gymflow/data/volley/volley_invite.dart';
import 'package:gymflow/models/volley.dart';
import 'package:gymflow/state/volley_cubit.dart';

VolleyCubit _cubit(KeyValueStore store) =>
    VolleyCubit(store, random: Random(5), now: () => DateTime(2026, 12, 27));

void main() {
  group('convite', () {
    test('vai e volta com jogador, segredo e ficha', () {
      final invite = VolleyInvite(
        playerId: 'p1',
        token: 'abc',
        playerName: 'João',
        organizer: 'Raquel',
        sentAt: DateTime(2026, 12, 27),
        card: VolleyCard(
          peladas: 3,
          matches: 6,
          wins: 4,
          losses: 2,
          history: [
            CardPelada(
              date: DateTime(2026, 12, 20),
              place: 'Praia',
              teamName: 'Manchete',
              wins: 2,
              losses: 0,
            ),
          ],
        ),
      );
      final back = VolleyInvite.decode(invite.encode());
      expect(back.playerId, 'p1');
      expect(back.token, 'abc');
      expect(back.playerName, 'João');
      expect(back.organizer, 'Raquel');
      expect(back.card.peladas, 3);
      expect(back.card.wins, 4);
      expect(back.card.history.single.teamName, 'Manchete');
      expect(back.card.winRate, closeTo(4 / 6, .001));
    });

    test('o código do link não leva o nível do jogador', () {
      final cubit = _cubit(MemoryStore());
      final player = cubit.addPlayer('Ana', level: VolleyLevel.profissional);
      final code = cubit.inviteFor(player.id)!.encode();
      final json = utf8.decode(
        base64Url.decode(code.padRight((code.length + 3) ~/ 4 * 4, '=')),
      );
      expect(json, contains('Ana'));
      expect(json, isNot(contains('profissional')));
      expect(json, isNot(contains('"lv"')));
    });

    test('link cortado ou estranho vira um aviso em português', () {
      expect(
        () => VolleyInvite.decode('isso-nao-e-um-convite'),
        throwsA(
          isA<VolleyInviteException>().having(
            (e) => e.message,
            'message',
            contains('organizador'),
          ),
        ),
      );
      final semJogador = base64Url
          .encode(utf8.encode(jsonEncode({'v': 1, 'tk': 'x'})))
          .replaceAll('=', '');
      expect(
        () => VolleyInvite.decode(semJogador),
        throwsA(isA<VolleyInviteException>()),
      );
    });

    test('convite de versão futura avisa para atualizar', () {
      final future = base64Url
          .encode(
            utf8.encode(jsonEncode({'v': 99, 'pid': 'p', 'tk': 't', 'n': 'X'})),
          )
          .replaceAll('=', '');
      expect(
        () => VolleyInvite.decode(future),
        throwsA(
          isA<VolleyInviteException>().having(
            (e) => e.message,
            'message',
            contains('Atualize'),
          ),
        ),
      );
    });
  });

  group('organizador', () {
    test('o segredo é criado uma vez e o link antigo continua valendo', () {
      final cubit = _cubit(MemoryStore());
      final player = cubit.addPlayer('Pedro');
      final first = cubit.inviteFor(player.id)!;
      final second = cubit.inviteFor(player.id)!;
      expect(first.token, second.token);
      expect(cubit.state.player(player.id)!.inviteToken, first.token);
      expect(cubit.state.player(player.id)!.invitedAt, isNotNull);

      final reset = cubit.resetInvite(player.id)!;
      expect(reset.token, isNot(first.token));
    });

    test('a ficha do convite sai das peladas do jogador', () {
      final cubit = _cubit(MemoryStore());
      final pelada = cubit.createPelada(
        date: DateTime(2026, 12, 27),
        place: 'Praia',
        mode: VolleyMode.areia,
      );
      final ids = [
        for (var i = 0; i < 8; i++) cubit.addPlayer('J$i').id,
      ];
      cubit.addParticipants(pelada.id, ids);
      cubit.generateTeams(pelada.id);
      final teams = cubit.state.pelada(pelada.id)!.teams;
      final match = cubit.startMatch(
        pelada.id,
        teamAId: teams[0].id,
        teamBId: teams[1].id,
        config: const MatchConfig(sets: 1, pointsPerSet: 2),
      )!;
      cubit.addPoint(pelada.id, match.id, teams[0].id);
      cubit.addPoint(pelada.id, match.id, teams[0].id);

      final winner = teams[0].playerIds.first;
      final card = cubit.cardFor(winner);
      expect(card.peladas, 1);
      expect(card.wins, 1);
      expect(card.matches, 1);
      expect(card.history.single.place, 'Praia');
      expect(card.history.single.teamName, teams[0].name);

      final loser = teams[1].playerIds.first;
      expect(cubit.cardFor(loser).wins, 0);
      expect(cubit.cardFor(loser).losses, 1);
    });
  });

  group('aparelho do jogador', () {
    test('abrir o link guarda a ficha no armazenamento e dá para desfazer', () {
      final store = MemoryStore();
      final cubit = _cubit(store);
      final invite = VolleyInvite(
        playerId: 'p9',
        token: 'segredo',
        playerName: 'Maria',
        organizer: 'Raquel',
        sentAt: DateTime(2026, 12, 20),
        card: const VolleyCard(peladas: 2, matches: 3, wins: 2, losses: 1),
      );

      cubit.claimInvite(invite);
      expect(cubit.state.link!.playerId, 'p9');
      expect(cubit.state.link!.token, 'segredo');
      expect(store.getString(volleyLinkKey), contains('Maria'));

      // outro cubit no mesmo aparelho continua vendo a ficha
      final fresh = _cubit(store)..load();
      expect(fresh.state.link!.playerName, 'Maria');
      expect(fresh.state.link!.card.wins, 2);

      fresh.clearLink();
      expect(fresh.state.link, isNull);
      expect(store.getString(volleyLinkKey), isNull);
    });

    test('abrir outro convite troca a ficha do aparelho', () {
      final cubit = _cubit(MemoryStore());
      VolleyInvite invite(String id, String name) => VolleyInvite(
        playerId: id,
        token: 't$id',
        playerName: name,
        sentAt: DateTime(2026, 12, 27),
      );
      cubit.claimInvite(invite('p1', 'João'));
      cubit.claimInvite(invite('p2', 'Maria'));
      expect(cubit.state.link!.playerId, 'p2');
    });
  });
}

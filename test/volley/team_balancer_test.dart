import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/domain/volley/team_balancer.dart';

List<DrawPlayer> players(List<int> weights) => [
  for (var i = 0; i < weights.length; i++) (id: 'p$i', weight: weights[i]),
];

Map<String, int> weightsOf(List<DrawPlayer> list) => {
  for (final p in list) p.id: p.weight,
};

void main() {
  final balancer = TeamBalancer(Random(7));

  test('14 jogadores no 4x4 dão 3 times e 2 reservas', () {
    final list = players(List.filled(14, 3));
    final draw = balancer.draw(
      players: list,
      teamSize: 4,
      teamCount: 14 ~/ 4,
    );
    expect(draw.teams, hasLength(3));
    expect(draw.teams.every((t) => t.length == 4), isTrue);
    expect(draw.reserves, hasLength(2));
    // ninguém em dois lugares ao mesmo tempo
    final all = [...draw.teams.expand((t) => t), ...draw.reserves];
    expect(all.toSet(), hasLength(14));
  });

  test('times ficam equilibrados mesmo com níveis desiguais', () {
    final list = players([5, 5, 4, 4, 3, 3, 2, 2, 1, 1, 1, 5]);
    final draw = balancer.draw(players: list, teamSize: 4, teamCount: 3);
    final w = weightsOf(list);
    final sums = [for (final t in draw.teams) TeamBalancer.strength(t, w)];
    expect(sums.reduce(max) - sums.reduce(min), lessThanOrEqualTo(1));
  });

  test('time incompleto: ninguém vira reserva e a média equilibra', () {
    final list = players([5, 4, 4, 3, 3, 2, 2, 1, 1, 1]);
    final draw = balancer.draw(
      players: list,
      teamSize: 4,
      teamCount: 3,
      incomplete: true,
    );
    expect(draw.reserves, isEmpty);
    expect(draw.teams.expand((t) => t).length, 10);
    final w = weightsOf(list);
    expect(TeamBalancer.spread(draw.teams, w), lessThanOrEqualTo(0.5));
  });

  test('o mesmo grupo sai em times diferentes (sorteio dentro do nível)', () {
    final list = players(List.filled(12, 3));
    final first = TeamBalancer(Random(1)).draw(
      players: list,
      teamSize: 4,
      teamCount: 3,
    );
    final second = TeamBalancer(Random(2)).draw(
      players: list,
      teamSize: 4,
      teamCount: 3,
    );
    expect(first.teams.first, isNot(equals(second.teams.first)));
  });

  test('sem gente suficiente devolve todo mundo como reserva', () {
    final draw = balancer.draw(
      players: players([3, 3]),
      teamSize: 4,
      teamCount: 0,
    );
    expect(draw.teams, isEmpty);
    expect(draw.reserves, hasLength(2));
  });

  test('força é a soma e a média divide pelo tamanho', () {
    final w = {'a': 5, 'b': 3};
    expect(TeamBalancer.strength(['a', 'b'], w), 8);
    expect(TeamBalancer.average(['a', 'b'], w), 4);
    expect(TeamBalancer.average([], w), 0);
  });
}

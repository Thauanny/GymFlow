import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/domain/volley/volley_rules.dart';
import 'package:gymflow/models/volley.dart';

bool over(
  int a,
  int b, {
  int target = 25,
  SetEndRule rule = SetEndRule.advantage,
  int cap = 30,
}) => VolleyRules.setIsOver(a, b, target: target, rule: rule, cap: cap);

void main() {
  group('fim do set', () {
    test('diferença de 2: 25x24 continua, 26x24 encerra', () {
      expect(over(24, 23), isFalse);
      expect(over(25, 24), isFalse);
      expect(over(26, 24), isTrue);
      expect(over(25, 23), isTrue);
      expect(over(30, 28), isTrue);
    });

    test('ponto direto: vence quem chegar primeiro', () {
      expect(over(25, 24, rule: SetEndRule.direct), isTrue);
      expect(over(24, 10, rule: SetEndRule.direct), isFalse);
    });

    test('teto encerra a disputa infinita', () {
      const capped = SetEndRule.cappedAdvantage;
      expect(over(29, 28, rule: capped), isFalse);
      expect(over(30, 29, rule: capped), isTrue);
      expect(over(30, 29), isFalse); // sem teto, continua
    });

    test('pontuação da areia e do set decisivo', () {
      expect(over(21, 19, target: 21), isTrue);
      expect(over(15, 14, target: 15), isFalse);
      expect(over(16, 14, target: 15), isTrue);
    });
  });

  group('quanto falta', () {
    test('conta pela pontuação e pela vantagem', () {
      expect(VolleyRules.pointsToClose(20, 10, target: 25, rule: SetEndRule.advantage, cap: 30), 5);
      // 24x24: um ponto não basta, mas é sempre "mais um" até abrir vantagem
      expect(VolleyRules.pointsToClose(24, 24, target: 25, rule: SetEndRule.advantage, cap: 30), 2);
      expect(VolleyRules.pointsToClose(24, 23, target: 25, rule: SetEndRule.advantage, cap: 30), 1);
      expect(VolleyRules.pointsToClose(26, 24, target: 25, rule: SetEndRule.advantage, cap: 30), isNull);
    });

    test('o teto limita o que falta', () {
      final falta = VolleyRules.pointsToClose(
        29,
        29,
        target: 25,
        rule: SetEndRule.cappedAdvantage,
        cap: 30,
      );
      expect(falta, 1);
    });

    test('ponto de set avisa dos dois lados', () {
      expect(
        VolleyRules.isSetPoint(24, 20, target: 25, rule: SetEndRule.advantage, cap: 30),
        isTrue,
      );
      expect(
        VolleyRules.isSetPoint(20, 24, target: 25, rule: SetEndRule.advantage, cap: 30),
        isTrue,
      );
      expect(
        VolleyRules.isSetPoint(20, 20, target: 25, rule: SetEndRule.advantage, cap: 30),
        isFalse,
      );
    });
  });

  group('troca de lado', () {
    test('areia: a cada 7 pontos somados', () {
      expect(VolleyRules.switchesSidesAt(7, every: 7), isTrue);
      expect(VolleyRules.switchesSidesAt(14, every: 7), isTrue);
      expect(VolleyRules.switchesSidesAt(8, every: 7), isFalse);
      expect(VolleyRules.switchesSidesAt(0, every: 7), isFalse);
    });

    test('quadra troca só no set decisivo, aos 8', () {
      const config = MatchConfig(sets: 3, switchEvery: 0, decisiveSwitchAt: 8);
      expect(VolleyRules.switchEveryFor(config, 1), 0);
      expect(VolleyRules.switchEveryFor(config, 3), 8);
      expect(VolleyRules.switchesSidesAt(10, every: 0), isFalse);
    });
  });

  group('partida', () {
    VolleyMatch match(List<String> setWinners, {int sets = 3}) => VolleyMatch(
      id: 'm',
      teamAId: 'a',
      teamBId: 'b',
      config: MatchConfig(sets: sets),
      startedAt: DateTime(2026),
      sets: [
        for (var i = 0; i < setWinners.length; i++)
          VolleySet(number: i + 1, closed: true, winnerTeamId: setWinners[i]),
      ],
    );

    test('vence quem fizer a maioria dos sets', () {
      expect(VolleyRules.matchWinner(match(['a'])), isNull);
      expect(VolleyRules.matchWinner(match(['a', 'b'])), isNull);
      expect(VolleyRules.matchWinner(match(['a', 'b', 'a'])), 'a');
      expect(VolleyRules.matchWinner(match(['b'], sets: 1)), 'b');
    });

    test('quem saca é quem fez o último ponto', () {
      final set = VolleySet(
        number: 1,
        points: [VolleyPoint('a', DateTime(2026)), VolleyPoint('b', DateTime(2026))],
      );
      expect(VolleyRules.serving(set, firstServe: 'a'), 'b');
      expect(
        VolleyRules.serving(const VolleySet(number: 1), firstServe: 'a'),
        'a',
      );
    });

    test('líder sai dos sets e, no empate, dos pontos', () {
      final tiedSets = VolleyMatch(
        id: 'm',
        teamAId: 'a',
        teamBId: 'b',
        config: const MatchConfig(sets: 3),
        startedAt: DateTime(2026),
        sets: [
          VolleySet(
            number: 1,
            points: [
              VolleyPoint('a', DateTime(2026)),
              VolleyPoint('a', DateTime(2026)),
              VolleyPoint('b', DateTime(2026)),
            ],
          ),
        ],
      );
      expect(VolleyRules.leader(tiedSets), 'a');
      expect(VolleyRules.leader(match(['a', 'b'])), isNull);
      expect(VolleyRules.leader(match(['a', 'b', 'a'])), 'a');
    });
  });
}

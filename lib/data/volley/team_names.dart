import 'dart:math';

/// Nomes de time sorteados na hora de montar os times (sem repetir na mesma
/// pelada e editáveis na tela).
const volleyTeamNames = <String>[
  'Manchete',
  'Cortada Seca',
  'Bloqueio Duplo',
  'Saque Viagem',
  'Peixinho',
  'Largadinha',
  'Toque de Mestre',
  'Rede Alta',
  'Pé na Areia',
  'Sol a Pino',
  'Maré Alta',
  'Vento Sul',
  'Quadra Nove',
  'Ponta Firme',
  'Levanta e Mata',
  'Defesa Total',
  'Fominhas',
  'Time do Chinelo',
  'Galera da Praia',
  'Saída de Rede',
];

/// [count] nomes sorteados, sem repetir. Se acabarem os nomes da lista,
/// continua com "Time 21", "Time 22"...
List<String> drawTeamNames(int count, {int Function(int)? pick}) {
  final pool = [...volleyTeamNames];
  final chosen = <String>[];
  final random = pick ?? _defaultPick;
  for (var i = 0; i < count; i++) {
    if (pool.isEmpty) {
      chosen.add('Time ${volleyTeamNames.length + i + 1}');
      continue;
    }
    chosen.add(pool.removeAt(random(pool.length)));
  }
  return chosen;
}

final _random = Random();

int _defaultPick(int max) => _random.nextInt(max);

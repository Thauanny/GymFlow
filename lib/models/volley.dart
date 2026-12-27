import 'dart:math';

/// Nível do jogador e o peso que ele tem no balanceamento dos times.
enum VolleyLevel {
  iniciante(1, 'Iniciante'),
  intermediario(2, 'Intermediário'),
  intermediarioAvancado(3, 'Intermediário avançado'),
  avancado(4, 'Avançado'),
  profissional(5, 'Profissional');

  final int weight;
  final String label;
  const VolleyLevel(this.weight, this.label);

  /// Nível de um peso guardado (fora da faixa, cai no intermediário).
  static VolleyLevel of(int weight) =>
      values.where((l) => l.weight == weight).firstOrNull ?? intermediario;

  /// Rótulo curto, para caber nas etiquetas.
  String get short => switch (this) {
    VolleyLevel.iniciante => 'Inic.',
    VolleyLevel.intermediario => 'Inter.',
    VolleyLevel.intermediarioAvancado => 'Inter. av.',
    VolleyLevel.avancado => 'Avanç.',
    VolleyLevel.profissional => 'Profis.',
  };
}

/// Identificador único (a lista de jogadores nunca é identificada pelo nome:
/// dois "João" na mesma pelada são dois registros diferentes).
String newVolleyId([Random? rnd]) {
  final r = rnd ?? Random();
  final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final salt = r.nextInt(1 << 20).toRadixString(36).padLeft(4, '0');
  return '$stamp$salt';
}

/// Jogador cadastrado pelo organizador e reaproveitado entre peladas.
///
/// No MVP não há login de jogador: este registro é dele, mas quem cria e
/// edita é o organizador. [accountId] fica vazio até existir conta; o convite
/// por link ([inviteToken]) é o caminho para o jogador assumir o registro sem
/// que outra pessoa pegue o histórico dele.
class VolleyPlayer {
  final String id;
  final String name;

  /// Nível atual (o nível usado em cada pelada fica copiado na participação).
  final VolleyLevel level;
  final DateTime createdAt;

  /// Conta vinculada (null no MVP).
  final String? accountId;

  /// Segredo do convite: só quem recebeu o link consegue vincular a conta.
  final String? inviteToken;
  final DateTime? invitedAt;

  /// Fora da lista de sugestões (não apaga o histórico).
  final bool archived;

  const VolleyPlayer({
    required this.id,
    required this.name,
    required this.createdAt,
    this.level = VolleyLevel.intermediario,
    this.accountId,
    this.inviteToken,
    this.invitedAt,
    this.archived = false,
  });

  VolleyPlayer copyWith({
    String? name,
    VolleyLevel? level,
    String? accountId,
    String? inviteToken,
    DateTime? invitedAt,
    bool? archived,
  }) => VolleyPlayer(
    id: id,
    name: name ?? this.name,
    createdAt: createdAt,
    level: level ?? this.level,
    accountId: accountId ?? this.accountId,
    inviteToken: inviteToken ?? this.inviteToken,
    invitedAt: invitedAt ?? this.invitedAt,
    archived: archived ?? this.archived,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'n': name,
    'lv': level.weight,
    'c': createdAt.toIso8601String(),
    if (accountId != null) 'acc': accountId,
    if (inviteToken != null) 'tk': inviteToken,
    if (invitedAt != null) 'iat': invitedAt!.toIso8601String(),
    if (archived) 'a': true,
  };

  factory VolleyPlayer.fromJson(Map<String, dynamic> j) => VolleyPlayer(
    id: j['id'] as String,
    name: (j['n'] as String?) ?? '',
    level: VolleyLevel.of((j['lv'] as num?)?.toInt() ?? 2),
    createdAt: DateTime.tryParse(j['c'] as String? ?? '') ?? DateTime.now(),
    accountId: j['acc'] as String?,
    inviteToken: j['tk'] as String?,
    invitedAt: DateTime.tryParse(j['iat'] as String? ?? ''),
    archived: j['a'] == true,
  );
}

/// Modalidade da pelada.
enum VolleyMode {
  areia('Areia', 4, 21, 15, 7, 5),
  quadra('Quadra', 6, 25, 15, 0, 8);

  /// Rótulo, tamanho de time padrão e pontuação padrão.
  final String label;
  final int defaultTeamSize, points, decisivePoints;

  /// Troca de lado a cada N pontos somados durante o set (0 = só no decisivo)
  /// e a quantos pontos trocar no set decisivo.
  final int switchEvery, decisiveSwitchAt;

  const VolleyMode(
    this.label,
    this.defaultTeamSize,
    this.points,
    this.decisivePoints,
    this.switchEvery,
    this.decisiveSwitchAt,
  );

  /// Tamanhos de time oferecidos na modalidade.
  List<int> get teamSizes =>
      this == VolleyMode.areia ? const [4, 5, 6] : const [6, 5, 4];

  static VolleyMode byName(String? n) =>
      values.asNameMap()[n] ?? VolleyMode.areia;
}

/// O que fazer com quem sobra depois de formar os times.
enum ReserveMode {
  /// Reservas em rodízio: entram no lugar de quem sai.
  rotation('Reservas em rodízio'),

  /// Um time joga com menos gente (a comparação de força usa a média).
  incomplete('Time incompleto');

  final String label;
  const ReserveMode(this.label);

  static ReserveMode byName(String? n) =>
      values.asNameMap()[n] ?? ReserveMode.rotation;
}

/// Presença de um jogador numa pelada. O nome e o nível ficam **copiados**
/// aqui: mudar o nível do jogador depois não altera o histórico.
class Participation {
  final String playerId;
  final String name;
  final VolleyLevel level;
  final bool present;

  const Participation({
    required this.playerId,
    required this.name,
    required this.level,
    this.present = true,
  });

  Participation copyWith({String? name, VolleyLevel? level, bool? present}) =>
      Participation(
        playerId: playerId,
        name: name ?? this.name,
        level: level ?? this.level,
        present: present ?? this.present,
      );

  Map<String, dynamic> toJson() => {
    'p': playerId,
    'n': name,
    'lv': level.weight,
    if (!present) 'x': true,
  };

  factory Participation.fromJson(Map<String, dynamic> j) => Participation(
    playerId: j['p'] as String,
    name: (j['n'] as String?) ?? '',
    level: VolleyLevel.of((j['lv'] as num?)?.toInt() ?? 2),
    present: j['x'] != true,
  );
}

/// Time montado para a pelada (a escalação é copiada; mudanças futuras no
/// cadastro não mexem no que já aconteceu).
class VolleyTeam {
  final String id;
  final String name;
  final List<String> playerIds;

  const VolleyTeam({
    required this.id,
    required this.name,
    required this.playerIds,
  });

  VolleyTeam copyWith({String? name, List<String>? playerIds}) => VolleyTeam(
    id: id,
    name: name ?? this.name,
    playerIds: playerIds ?? this.playerIds,
  );

  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'p': playerIds};

  factory VolleyTeam.fromJson(Map<String, dynamic> j) => VolleyTeam(
    id: j['id'] as String,
    name: (j['n'] as String?) ?? '',
    playerIds: [for (final p in (j['p'] as List? ?? const [])) p as String],
  );
}

/// Como o set termina quando os times chegam na pontuação combinada.
enum SetEndRule {
  /// Regra oficial: 25x24 continua, 26x24 encerra.
  advantage('Diferença de 2'),

  /// Vence quem chegar primeiro à pontuação.
  direct('Ponto direto'),

  /// Diferença de 2, mas com teto (ex.: até 30).
  cappedAdvantage('Diferença de 2 com teto');

  final String label;
  const SetEndRule(this.label);

  static SetEndRule byName(String? n) => values.asNameMap()[n] ?? advantage;
}

/// Configuração de uma partida (copiada da pelada e ajustável por partida).
class MatchConfig {
  /// 1, 3 ou 5 sets.
  final int sets;
  final int pointsPerSet, decisivePoints;
  final SetEndRule rule;

  /// Teto da regra "diferença de 2 com teto".
  final int cap;

  /// O set encerra sozinho ao bater a pontuação ou espera confirmação.
  final bool autoEndSet;

  /// Troca de lado a cada N pontos somados (0 = não avisa) e a quantos
  /// pontos avisar no set decisivo.
  final int switchEvery, decisiveSwitchAt;

  const MatchConfig({
    this.sets = 1,
    this.pointsPerSet = 21,
    this.decisivePoints = 15,
    this.rule = SetEndRule.advantage,
    this.cap = 30,
    this.autoEndSet = true,
    this.switchEvery = 7,
    this.decisiveSwitchAt = 5,
  });

  /// Padrões da modalidade.
  factory MatchConfig.forMode(VolleyMode mode, {int sets = 1}) => MatchConfig(
    sets: sets,
    pointsPerSet: mode.points,
    decisivePoints: mode.decisivePoints,
    cap: mode.points + 5,
    switchEvery: mode.switchEvery,
    decisiveSwitchAt: mode.decisiveSwitchAt,
  );

  /// Sets necessários para vencer a partida.
  int get setsToWin => sets ~/ 2 + 1;

  /// O set [number] (1..sets) é o decisivo?
  bool isDecisive(int number) => sets > 1 && number == sets;

  /// Pontuação do set [number].
  int targetFor(int number) =>
      isDecisive(number) ? decisivePoints : pointsPerSet;

  MatchConfig copyWith({
    int? sets,
    int? pointsPerSet,
    int? decisivePoints,
    SetEndRule? rule,
    int? cap,
    bool? autoEndSet,
    int? switchEvery,
    int? decisiveSwitchAt,
  }) => MatchConfig(
    sets: sets ?? this.sets,
    pointsPerSet: pointsPerSet ?? this.pointsPerSet,
    decisivePoints: decisivePoints ?? this.decisivePoints,
    rule: rule ?? this.rule,
    cap: cap ?? this.cap,
    autoEndSet: autoEndSet ?? this.autoEndSet,
    switchEvery: switchEvery ?? this.switchEvery,
    decisiveSwitchAt: decisiveSwitchAt ?? this.decisiveSwitchAt,
  );

  Map<String, dynamic> toJson() => {
    's': sets,
    'pp': pointsPerSet,
    'dp': decisivePoints,
    'r': rule.name,
    'cap': cap,
    if (!autoEndSet) 'man': true,
    'sw': switchEvery,
    'dsw': decisiveSwitchAt,
  };

  factory MatchConfig.fromJson(Map<String, dynamic> j) => MatchConfig(
    sets: (j['s'] as num?)?.toInt() ?? 1,
    pointsPerSet: (j['pp'] as num?)?.toInt() ?? 21,
    decisivePoints: (j['dp'] as num?)?.toInt() ?? 15,
    rule: SetEndRule.byName(j['r'] as String?),
    cap: (j['cap'] as num?)?.toInt() ?? 30,
    autoEndSet: j['man'] != true,
    switchEvery: (j['sw'] as num?)?.toInt() ?? 0,
    decisiveSwitchAt: (j['dsw'] as num?)?.toInt() ?? 0,
  );
}

/// Um ponto marcado: fica guardado ponto a ponto (é o que permite desfazer,
/// retomar a partida e, depois, qualquer estatística).
class VolleyPoint {
  final String teamId;
  final DateTime at;

  const VolleyPoint(this.teamId, this.at);

  List<Object> toJson() => [teamId, at.millisecondsSinceEpoch];

  factory VolleyPoint.fromJson(List j) => VolleyPoint(
    j[0] as String,
    DateTime.fromMillisecondsSinceEpoch((j[1] as num).toInt()),
  );
}

/// Um set da partida.
class VolleySet {
  final int number;
  final List<VolleyPoint> points;
  final bool closed;
  final String? winnerTeamId;

  const VolleySet({
    required this.number,
    this.points = const [],
    this.closed = false,
    this.winnerTeamId,
  });

  int scoreOf(String teamId) =>
      points.where((p) => p.teamId == teamId).length;

  int get total => points.length;

  bool get isEmpty => points.isEmpty;

  /// Quem fez o último ponto (e portanto saca agora).
  String? get lastScorer => points.lastOrNull?.teamId;

  VolleySet copyWith({
    List<VolleyPoint>? points,
    bool? closed,
    String? winnerTeamId,
    bool clearWinner = false,
  }) => VolleySet(
    number: number,
    points: points ?? this.points,
    closed: closed ?? this.closed,
    winnerTeamId: clearWinner ? null : (winnerTeamId ?? this.winnerTeamId),
  );

  Map<String, dynamic> toJson() => {
    'n': number,
    'p': [for (final p in points) p.toJson()],
    if (closed) 'c': true,
    if (winnerTeamId != null) 'w': winnerTeamId,
  };

  factory VolleySet.fromJson(Map<String, dynamic> j) => VolleySet(
    number: (j['n'] as num?)?.toInt() ?? 1,
    points: [
      for (final p in (j['p'] as List? ?? const []))
        VolleyPoint.fromJson(p as List),
    ],
    closed: j['c'] == true,
    winnerTeamId: j['w'] as String?,
  );
}

enum MatchStatus {
  /// Em andamento (dá para retomar de onde parou).
  live,
  done,

  /// Encerrada antes do fim e salva como W.O.
  wo,
}

/// Uma partida entre dois times da pelada.
class VolleyMatch {
  final String id;
  final String teamAId, teamBId;
  final MatchConfig config;
  final List<VolleySet> sets;
  final MatchStatus status;
  final String? winnerTeamId;

  /// Time que começou sacando (o indicador de saque parte daqui).
  final String? firstServe;
  final DateTime startedAt;
  final DateTime? endedAt;

  const VolleyMatch({
    required this.id,
    required this.teamAId,
    required this.teamBId,
    required this.config,
    required this.startedAt,
    this.sets = const [],
    this.status = MatchStatus.live,
    this.winnerTeamId,
    this.firstServe,
    this.endedAt,
  });

  bool get isLive => status == MatchStatus.live;
  bool get counts => status != MatchStatus.live;

  String get loserTeamId =>
      winnerTeamId == teamAId ? teamBId : teamAId;

  /// Sets ganhos por [teamId].
  int setsWonBy(String teamId) =>
      sets.where((s) => s.winnerTeamId == teamId).length;

  /// Pontos somados por [teamId] em todos os sets.
  int pointsOf(String teamId) =>
      sets.fold(0, (a, s) => a + s.scoreOf(teamId));

  /// Set em andamento (o último ainda aberto).
  VolleySet? get openSet => sets.where((s) => !s.closed).lastOrNull;

  /// Placar em sets, como "2 x 1".
  String get setScore => '${setsWonBy(teamAId)} x ${setsWonBy(teamBId)}';

  VolleyMatch copyWith({
    List<VolleySet>? sets,
    MatchStatus? status,
    String? winnerTeamId,
    String? firstServe,
    DateTime? endedAt,
    MatchConfig? config,
  }) => VolleyMatch(
    id: id,
    teamAId: teamAId,
    teamBId: teamBId,
    config: config ?? this.config,
    startedAt: startedAt,
    sets: sets ?? this.sets,
    status: status ?? this.status,
    winnerTeamId: winnerTeamId ?? this.winnerTeamId,
    firstServe: firstServe ?? this.firstServe,
    endedAt: endedAt ?? this.endedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'a': teamAId,
    'b': teamBId,
    'cfg': config.toJson(),
    'st': [for (final s in sets) s.toJson()],
    's': status.name,
    if (winnerTeamId != null) 'w': winnerTeamId,
    if (firstServe != null) 'fs': firstServe,
    'd': startedAt.toIso8601String(),
    if (endedAt != null) 'e': endedAt!.toIso8601String(),
  };

  factory VolleyMatch.fromJson(Map<String, dynamic> j) => VolleyMatch(
    id: j['id'] as String,
    teamAId: j['a'] as String,
    teamBId: j['b'] as String,
    config: MatchConfig.fromJson(
      Map<String, dynamic>.from(j['cfg'] as Map? ?? const {}),
    ),
    sets: [
      for (final s in (j['st'] as List? ?? const []))
        VolleySet.fromJson(Map<String, dynamic>.from(s as Map)),
    ],
    status: MatchStatus.values.asNameMap()[j['s']] ?? MatchStatus.live,
    winnerTeamId: j['w'] as String?,
    firstServe: j['fs'] as String?,
    startedAt: DateTime.tryParse(j['d'] as String? ?? '') ?? DateTime.now(),
    endedAt: DateTime.tryParse(j['e'] as String? ?? ''),
  );
}

enum PeladaStatus { open, done }

/// Uma pelada: participantes, times, partidas e o ranking do dia.
class Pelada {
  final String id;
  final DateTime date;
  final String place;
  final VolleyMode mode;
  final int teamSize;
  final PeladaStatus status;
  final ReserveMode reserveMode;
  final List<Participation> participants;
  final List<VolleyTeam> teams;

  /// Quem sobrou dos times (reservas em rodízio).
  final List<String> reserves;
  final List<VolleyMatch> matches;

  /// Sets padrão das partidas desta pelada.
  final int sets;
  final SetEndRule rule;

  const Pelada({
    required this.id,
    required this.date,
    required this.place,
    required this.mode,
    required this.teamSize,
    this.status = PeladaStatus.open,
    this.reserveMode = ReserveMode.rotation,
    this.participants = const [],
    this.teams = const [],
    this.reserves = const [],
    this.matches = const [],
    this.sets = 1,
    this.rule = SetEndRule.advantage,
  });

  bool get isOpen => status == PeladaStatus.open;

  List<Participation> get present => [
    for (final p in participants)
      if (p.present) p,
  ];

  /// Participação de [playerId] (null se ele não está na pelada).
  Participation? participant(String playerId) =>
      participants.where((p) => p.playerId == playerId).firstOrNull;

  VolleyTeam? team(String? id) =>
      teams.where((t) => t.id == id).firstOrNull;

  /// Nome do time (ou um traço, se o time foi refeito).
  String teamName(String? id) => team(id)?.name ?? '—';

  VolleyMatch? get liveMatch => matches.where((m) => m.isLive).firstOrNull;

  /// Partidas que contam para o ranking (W.O. conta; descartadas somem).
  List<VolleyMatch> get playedMatches => [
    for (final m in matches)
      if (m.counts) m,
  ];

  /// Quantos times cabem com os presentes, no modo de reservas escolhido.
  int get teamCount {
    final n = present.length;
    if (n < teamSize) {
      // sem gente para um time inteiro, só sai jogo com time incompleto
      return reserveMode == ReserveMode.incomplete && n >= 2 ? 1 : 0;
    }
    return reserveMode == ReserveMode.incomplete
        ? (n + teamSize - 1) ~/ teamSize
        : n ~/ teamSize;
  }

  /// Configuração padrão das partidas desta pelada.
  MatchConfig get config => MatchConfig.forMode(
    mode,
    sets: sets,
  ).copyWith(rule: rule);

  Pelada copyWith({
    DateTime? date,
    String? place,
    VolleyMode? mode,
    int? teamSize,
    PeladaStatus? status,
    ReserveMode? reserveMode,
    List<Participation>? participants,
    List<VolleyTeam>? teams,
    List<String>? reserves,
    List<VolleyMatch>? matches,
    int? sets,
    SetEndRule? rule,
  }) => Pelada(
    id: id,
    date: date ?? this.date,
    place: place ?? this.place,
    mode: mode ?? this.mode,
    teamSize: teamSize ?? this.teamSize,
    status: status ?? this.status,
    reserveMode: reserveMode ?? this.reserveMode,
    participants: participants ?? this.participants,
    teams: teams ?? this.teams,
    reserves: reserves ?? this.reserves,
    matches: matches ?? this.matches,
    sets: sets ?? this.sets,
    rule: rule ?? this.rule,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'd': date.toIso8601String(),
    'l': place,
    'm': mode.name,
    'ts': teamSize,
    's': status.name,
    'rm': reserveMode.name,
    'pa': [for (final p in participants) p.toJson()],
    't': [for (final t in teams) t.toJson()],
    if (reserves.isNotEmpty) 'rs': reserves,
    'mt': [for (final m in matches) m.toJson()],
    'st': sets,
    'r': rule.name,
  };

  factory Pelada.fromJson(Map<String, dynamic> j) => Pelada(
    id: j['id'] as String,
    date: DateTime.tryParse(j['d'] as String? ?? '') ?? DateTime.now(),
    place: (j['l'] as String?) ?? '',
    mode: VolleyMode.byName(j['m'] as String?),
    teamSize: (j['ts'] as num?)?.toInt() ?? 4,
    status: PeladaStatus.values.asNameMap()[j['s']] ?? PeladaStatus.open,
    reserveMode: ReserveMode.byName(j['rm'] as String?),
    participants: [
      for (final p in (j['pa'] as List? ?? const []))
        Participation.fromJson(Map<String, dynamic>.from(p as Map)),
    ],
    teams: [
      for (final t in (j['t'] as List? ?? const []))
        VolleyTeam.fromJson(Map<String, dynamic>.from(t as Map)),
    ],
    reserves: [for (final r in (j['rs'] as List? ?? const [])) r as String],
    matches: [
      for (final m in (j['mt'] as List? ?? const []))
        VolleyMatch.fromJson(Map<String, dynamic>.from(m as Map)),
    ],
    sets: (j['st'] as num?)?.toInt() ?? 1,
    rule: SetEndRule.byName(j['r'] as String?),
  );
}

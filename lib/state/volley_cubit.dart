import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/storage/key_value_store.dart';
import '../data/volley/team_names.dart';
import '../data/volley/volley_invite.dart';
import '../domain/volley/team_balancer.dart';
import '../domain/volley/volley_ranking.dart';
import '../domain/volley/volley_rules.dart';
import '../models/volley.dart';

/// Chaves do vôlei no armazenamento. São do aparelho (do organizador), não do
/// aluno ativo do modo personal: a pelada é dele, não de um aluno.
const volleyPlayersKey = 'volley_players';
const volleyPeladasKey = 'volley_peladas';
const volleyLinkKey = 'volley_link';
const volleyOrganizerKey = 'volley_organizer';

/// Como encerrar uma partida antes do fim.
enum EndEarly {
  /// Salva como W.O. (um time desistiu).
  wo,

  /// Dá a vitória a quem está na frente.
  leader,

  /// Descarta: a partida some e não conta no ranking.
  discard,
}

/// Resultado de colar uma lista de nomes.
class ImportedNames {
  /// Registros criados agora.
  final List<VolleyPlayer> added;

  /// Nomes que já existiam no cadastro e foram reaproveitados.
  final List<VolleyPlayer> reused;

  const ImportedNames(this.added, this.reused);

  List<VolleyPlayer> get all => [...added, ...reused];
}

class VolleyState {
  /// Cadastro de jogadores do organizador (reaproveitado entre peladas).
  final List<VolleyPlayer> players;

  /// Peladas, da mais recente para a mais antiga.
  final List<Pelada> peladas;

  /// Preenchido quando este aparelho abriu um convite de jogador.
  final VolleyLink? link;

  /// Nome do organizador (vai no convite e no compartilhamento).
  final String organizer;

  const VolleyState({
    this.players = const [],
    this.peladas = const [],
    this.link,
    this.organizer = '',
  });

  /// Jogadores ativos, em ordem alfabética.
  List<VolleyPlayer> get roster => [
    for (final p in players)
      if (!p.archived) p,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  VolleyPlayer? player(String id) =>
      players.where((p) => p.id == id).firstOrNull;

  /// Nome do jogador [id] (ou o nome copiado na pelada, se o registro sumiu).
  String nameOf(String id, {Pelada? inPelada}) =>
      inPelada?.participant(id)?.name ?? player(id)?.name ?? 'Jogador';

  Pelada? pelada(String id) => peladas.where((p) => p.id == id).firstOrNull;

  /// Pelada aberta mais recente (a "de hoje").
  Pelada? get openPelada => peladas.where((p) => p.isOpen).firstOrNull;

  /// Ranking individual de todas as peladas.
  List<PlayerStanding> get playerRanking => VolleyRanking.ofPlayers(peladas);

  /// Registros com este nome (para o organizador decidir se é o mesmo João).
  List<VolleyPlayer> byName(String name) {
    final key = _nameKey(name);
    return [
      for (final p in roster)
        if (_nameKey(p.name) == key) p,
    ];
  }

  static String _nameKey(String name) => name.trim().toLowerCase();
}

/// Vôlei: cadastro de jogadores, peladas, times, placar e rankings.
///
/// Tudo fica no armazenamento do aparelho (não há banco de dados nem login).
/// O jogador é um registro criado pelo organizador, com [VolleyPlayer.id]
/// próprio; o nome nunca identifica ninguém.
class VolleyCubit extends Cubit<VolleyState> {
  final KeyValueStore _store;
  final TeamBalancer _balancer;
  final Random _rnd;
  final DateTime Function() _now;

  VolleyCubit(
    this._store, {
    TeamBalancer? balancer,
    Random? random,
    DateTime Function()? now,
  }) : _balancer = balancer ?? TeamBalancer(random),
       _rnd = random ?? Random(),
       _now = now ?? DateTime.now,
       super(const VolleyState());

  void load() {
    emit(
      VolleyState(
        players: _store.readList(volleyPlayersKey, VolleyPlayer.fromJson),
        peladas: _sorted(_store.readList(volleyPeladasKey, Pelada.fromJson)),
        link: VolleyLink.fromJson(_store.readMap(volleyLinkKey)),
        organizer: _store.getString(volleyOrganizerKey) ?? '',
      ),
    );
  }

  List<Pelada> _sorted(List<Pelada> l) =>
      [...l]..sort((a, b) => b.date.compareTo(a.date));

  void _savePlayers(List<VolleyPlayer> players) {
    _store.writeList(volleyPlayersKey, players.map((p) => p.toJson()));
    emit(
      VolleyState(
        players: players,
        peladas: state.peladas,
        link: state.link,
        organizer: state.organizer,
      ),
    );
  }

  void _savePeladas(List<Pelada> peladas) {
    final sorted = _sorted(peladas);
    _store.writeList(volleyPeladasKey, sorted.map((p) => p.toJson()));
    emit(
      VolleyState(
        players: state.players,
        peladas: sorted,
        link: state.link,
        organizer: state.organizer,
      ),
    );
  }

  /// Grava a pelada [p] no lugar da versão anterior.
  void _put(Pelada p) => _savePeladas([
    for (final x in state.peladas)
      if (x.id == p.id) p else x,
  ]);

  /// Roda [change] na pelada [id] e grava o resultado.
  void _edit(String id, Pelada Function(Pelada) change) {
    final p = state.pelada(id);
    if (p == null) return;
    _put(change(p));
  }

  void setOrganizer(String name) {
    _store.setString(volleyOrganizerKey, name.trim());
    emit(
      VolleyState(
        players: state.players,
        peladas: state.peladas,
        link: state.link,
        organizer: name.trim(),
      ),
    );
  }

  // ---------------------------------------------------------------- jogadores

  /// Cria um registro de jogador. Mesmo com um nome já cadastrado, o registro
  /// é novo e tem identificador próprio: dois "João" não misturam histórico.
  VolleyPlayer addPlayer(
    String name, {
    VolleyLevel level = VolleyLevel.intermediario,
  }) {
    final player = VolleyPlayer(
      id: newVolleyId(_rnd),
      name: name.trim(),
      level: level,
      createdAt: _now(),
    );
    _savePlayers([...state.players, player]);
    return player;
  }

  void renamePlayer(String id, String name) => _updatePlayer(
    id,
    (p) => p.copyWith(name: name.trim()),
  );

  void setLevel(String id, VolleyLevel level) =>
      _updatePlayer(id, (p) => p.copyWith(level: level));

  /// Tira o jogador da lista de sugestões sem apagar o histórico dele.
  void archivePlayer(String id, {bool archived = true}) =>
      _updatePlayer(id, (p) => p.copyWith(archived: archived));

  void _updatePlayer(String id, VolleyPlayer Function(VolleyPlayer) change) {
    _savePlayers([
      for (final p in state.players)
        if (p.id == id) change(p) else p,
    ]);
  }

  /// Apaga o registro e as participações dele nas peladas.
  void deletePlayer(String id) {
    _savePlayers([
      for (final p in state.players)
        if (p.id != id) p,
    ]);
    _savePeladas([
      for (final pelada in state.peladas)
        pelada.copyWith(
          participants: [
            for (final part in pelada.participants)
              if (part.playerId != id) part,
          ],
          teams: [
            for (final t in pelada.teams)
              t.copyWith(
                playerIds: [
                  for (final pid in t.playerIds)
                    if (pid != id) pid,
                ],
              ),
          ],
          reserves: [
            for (final r in pelada.reserves)
              if (r != id) r,
          ],
        ),
    ]);
  }

  /// Cria registros para uma lista colada. [asNew] força registro novo para
  /// um nome que já existe (o segundo "João" do grupo).
  ImportedNames importNames(
    List<String> names, {
    Set<String> asNew = const {},
    VolleyLevel level = VolleyLevel.intermediario,
  }) {
    final added = <VolleyPlayer>[];
    final reused = <VolleyPlayer>[];
    final players = [...state.players];
    for (final name in names) {
      final clean = name.trim();
      if (clean.isEmpty) continue;
      final existing = state.byName(clean);
      if (existing.isNotEmpty && !asNew.contains(clean)) {
        reused.add(existing.first);
        continue;
      }
      final player = VolleyPlayer(
        id: newVolleyId(_rnd),
        name: clean,
        level: level,
        createdAt: _now(),
      );
      players.add(player);
      added.add(player);
    }
    if (added.isNotEmpty) _savePlayers(players);
    return ImportedNames(added, reused);
  }

  // ------------------------------------------------------------------ peladas

  Pelada createPelada({
    required DateTime date,
    required String place,
    required VolleyMode mode,
    int? teamSize,
    int sets = 1,
    SetEndRule rule = SetEndRule.advantage,
  }) {
    final pelada = Pelada(
      id: newVolleyId(_rnd),
      date: date,
      place: place.trim(),
      mode: mode,
      teamSize: teamSize ?? mode.defaultTeamSize,
      sets: sets,
      rule: rule,
    );
    _savePeladas([pelada, ...state.peladas]);
    return pelada;
  }

  void updatePelada(
    String id, {
    DateTime? date,
    String? place,
    VolleyMode? mode,
    int? teamSize,
    int? sets,
    SetEndRule? rule,
  }) => _edit(
    id,
    (p) => p.copyWith(
      date: date,
      place: place?.trim(),
      mode: mode,
      teamSize: teamSize,
      sets: sets,
      rule: rule,
    ),
  );

  void deletePelada(String id) => _savePeladas([
    for (final p in state.peladas)
      if (p.id != id) p,
  ]);

  void finishPelada(String id) =>
      _edit(id, (p) => p.copyWith(status: PeladaStatus.done));

  void reopenPelada(String id) =>
      _edit(id, (p) => p.copyWith(status: PeladaStatus.open));

  /// Põe jogadores do cadastro na pelada (copiando nome e nível do dia).
  void addParticipants(String peladaId, Iterable<String> playerIds) => _edit(
    peladaId,
    (p) {
      final have = {for (final x in p.participants) x.playerId};
      return p.copyWith(
        participants: [
          ...p.participants,
          for (final id in playerIds)
            if (!have.contains(id) && state.player(id) != null)
              Participation(
                playerId: id,
                name: state.player(id)!.name,
                level: state.player(id)!.level,
              ),
        ],
      );
    },
  );

  void removeParticipant(String peladaId, String playerId) => _edit(
    peladaId,
    (p) => p.copyWith(
      participants: [
        for (final x in p.participants)
          if (x.playerId != playerId) x,
      ],
      teams: [
        for (final t in p.teams)
          t.copyWith(
            playerIds: [
              for (final id in t.playerIds)
                if (id != playerId) id,
            ],
          ),
      ],
      reserves: [
        for (final r in p.reserves)
          if (r != playerId) r,
      ],
    ),
  );

  /// Marca quem chegou (só os presentes entram no sorteio).
  void togglePresence(String peladaId, String playerId, [bool? present]) =>
      _edit(
        peladaId,
        (p) => p.copyWith(
          participants: [
            for (final x in p.participants)
              if (x.playerId == playerId)
                x.copyWith(present: present ?? !x.present)
              else
                x,
          ],
        ),
      );

  void setAllPresent(String peladaId, bool present) => _edit(
    peladaId,
    (p) => p.copyWith(
      participants: [
        for (final x in p.participants) x.copyWith(present: present),
      ],
    ),
  );

  /// Ajusta o nível de um jogador **no dia** (não mexe no cadastro dele).
  void setDayLevel(String peladaId, String playerId, VolleyLevel level) =>
      _edit(
        peladaId,
        (p) => p.copyWith(
          participants: [
            for (final x in p.participants)
              if (x.playerId == playerId) x.copyWith(level: level) else x,
          ],
        ),
      );

  void setReserveMode(String peladaId, ReserveMode mode) =>
      _edit(peladaId, (p) => p.copyWith(reserveMode: mode));

  // -------------------------------------------------------------------- times

  /// Sorteia os times dos presentes. Mantém os nomes já escolhidos quando a
  /// quantidade de times não muda (o organizador pode ter editado).
  void generateTeams(String peladaId) => _edit(peladaId, (p) {
    final present = p.present;
    final count = p.teamCount;
    if (count < 1) return p.copyWith(teams: const [], reserves: const []);
    final draw = _balancer.draw(
      players: [
        for (final part in present)
          (id: part.playerId, weight: part.level.weight),
      ],
      teamSize: p.teamSize,
      teamCount: count,
      incomplete: p.reserveMode == ReserveMode.incomplete,
    );
    final names = p.teams.length == count
        ? [for (final t in p.teams) t.name]
        : drawTeamNames(count, pick: _rnd.nextInt);
    return p.copyWith(
      teams: [
        for (var i = 0; i < draw.teams.length; i++)
          VolleyTeam(
            id: p.teams.length == count
                ? p.teams[i].id
                : '${newVolleyId(_rnd)}-$i',
            name: names[i],
            playerIds: draw.teams[i],
          ),
      ],
      reserves: draw.reserves,
      // os times mudaram: as partidas anteriores continuam no histórico
    );
  });

  void renameTeam(String peladaId, String teamId, String name) => _edit(
    peladaId,
    (p) => p.copyWith(
      teams: [
        for (final t in p.teams)
          if (t.id == teamId) t.copyWith(name: name.trim()) else t,
      ],
    ),
  );

  /// Troca dois jogadores de time (ou um titular por um reserva), sem refazer
  /// o sorteio. Serve para quem chega atrasado, sai ou se machuca.
  void swapPlayers(String peladaId, String aId, String bId) =>
      _edit(peladaId, (p) {
        if (aId == bId) return p;
        final teams = [
          for (final t in p.teams)
            t.copyWith(
              playerIds: [
                for (final id in t.playerIds)
                  if (id == aId) bId else if (id == bId) aId else id,
              ],
            ),
        ];
        return p.copyWith(
          teams: teams,
          reserves: [
            for (final r in p.reserves)
              if (r == aId) bId else if (r == bId) aId else r,
          ],
        );
      });

  /// Move um jogador para [teamId] (null = banco de reservas).
  void movePlayer(String peladaId, String playerId, String? teamId) =>
      _edit(peladaId, (p) {
        final teams = [
          for (final t in p.teams)
            t.copyWith(
              playerIds: [
                for (final id in t.playerIds)
                  if (id != playerId) id,
                if (t.id == teamId) playerId,
              ],
            ),
        ];
        return p.copyWith(
          teams: teams,
          reserves: [
            for (final r in p.reserves)
              if (r != playerId) r,
            if (teamId == null) playerId,
          ],
        );
      });

  // ----------------------------------------------------------------- partidas

  /// Começa uma partida entre dois times. Se já houver uma em andamento, ela
  /// continua (a nova não é criada).
  VolleyMatch? startMatch(
    String peladaId, {
    required String teamAId,
    required String teamBId,
    MatchConfig? config,
    String? firstServe,
  }) {
    final p = state.pelada(peladaId);
    if (p == null || p.liveMatch != null || teamAId == teamBId) {
      return p?.liveMatch;
    }
    final match = VolleyMatch(
      id: newVolleyId(_rnd),
      teamAId: teamAId,
      teamBId: teamBId,
      config: config ?? p.config,
      startedAt: _now(),
      firstServe: firstServe ?? teamAId,
      sets: const [VolleySet(number: 1)],
    );
    _put(p.copyWith(matches: [...p.matches, match]));
    return match;
  }

  /// Marca um ponto para [teamId] na partida em andamento.
  void addPoint(String peladaId, String matchId, String teamId) =>
      _editMatch(peladaId, matchId, (m) {
        if (!m.isLive) return m;
        final open = m.openSet;
        if (open == null) return m;
        final sets = [...m.sets];
        sets[sets.length - 1] = open.copyWith(
          points: [...open.points, VolleyPoint(teamId, _now())],
        );
        final next = m.copyWith(sets: sets);
        return m.config.autoEndSet ? _closeIfOver(next) : next;
      });

  /// Desfaz o último ponto (toque errado acontece). Reabre o set anterior, e
  /// até a partida encerrada, se o último ponto foi o que fechou tudo.
  void undoPoint(String peladaId, String matchId) =>
      _editMatch(peladaId, matchId, (m) {
        var sets = [...m.sets];
        // tira um set recém-aberto e vazio para voltar ao set anterior
        while (sets.length > 1 && sets.last.isEmpty && !sets.last.closed) {
          sets = sets.sublist(0, sets.length - 1);
        }
        if (sets.isEmpty || sets.last.isEmpty) return m;
        final last = sets.last;
        sets[sets.length - 1] = last.copyWith(
          points: last.points.sublist(0, last.points.length - 1),
          closed: false,
          clearWinner: true,
        );
        return VolleyMatch(
          id: m.id,
          teamAId: m.teamAId,
          teamBId: m.teamBId,
          config: m.config,
          startedAt: m.startedAt,
          sets: sets,
          status: MatchStatus.live,
          firstServe: m.firstServe,
        );
      });

  /// Encerra o set quando a confirmação é manual.
  void confirmSet(String peladaId, String matchId) =>
      _editMatch(peladaId, matchId, _closeIfOver);

  /// Fecha o set se o placar já permite e, se a partida acabou, encerra.
  VolleyMatch _closeIfOver(VolleyMatch m) {
    final open = m.openSet;
    if (open == null) return m;
    final a = open.scoreOf(m.teamAId), b = open.scoreOf(m.teamBId);
    final over = VolleyRules.setIsOver(
      a,
      b,
      target: m.config.targetFor(open.number),
      rule: m.config.rule,
      cap: m.config.cap,
    );
    if (!over || a == b) return m;
    final sets = [...m.sets];
    sets[sets.length - 1] = open.copyWith(
      closed: true,
      winnerTeamId: a > b ? m.teamAId : m.teamBId,
    );
    final closed = m.copyWith(sets: sets);
    final winner = VolleyRules.matchWinner(closed);
    if (winner != null) {
      return closed.copyWith(
        status: MatchStatus.done,
        winnerTeamId: winner,
        endedAt: _now(),
      );
    }
    return closed.copyWith(
      sets: [...sets, VolleySet(number: sets.length + 1)],
    );
  }

  /// Encerra antes do fim: W.O. (informando [winnerTeamId]), vitória de quem
  /// lidera, ou descarta a partida.
  void endMatchEarly(
    String peladaId,
    String matchId,
    EndEarly how, {
    String? winnerTeamId,
  }) {
    if (how == EndEarly.discard) {
      _edit(
        peladaId,
        (p) => p.copyWith(
          matches: [
            for (final m in p.matches)
              if (m.id != matchId) m,
          ],
        ),
      );
      return;
    }
    _editMatch(peladaId, matchId, (m) {
      final winner = how == EndEarly.wo
          ? winnerTeamId
          : VolleyRules.leader(m);
      if (winner == null) return m; // empate total: nada a declarar
      // o set em aberto fica como está (o placar parcial conta nos pontos)
      final sets = [
        for (final s in m.sets)
          if (s.closed || s.points.isNotEmpty)
            s.copyWith(
              closed: true,
              winnerTeamId: s.closed
                  ? s.winnerTeamId
                  : (s.scoreOf(m.teamAId) == s.scoreOf(m.teamBId)
                        ? winner
                        : (s.scoreOf(m.teamAId) > s.scoreOf(m.teamBId)
                              ? m.teamAId
                              : m.teamBId)),
            ),
      ];
      return m.copyWith(
        sets: sets,
        status: how == EndEarly.wo ? MatchStatus.wo : MatchStatus.done,
        winnerTeamId: winner,
        endedAt: _now(),
      );
    });
  }

  void deleteMatch(String peladaId, String matchId) => _edit(
    peladaId,
    (p) => p.copyWith(
      matches: [
        for (final m in p.matches)
          if (m.id != matchId) m,
      ],
    ),
  );

  void _editMatch(
    String peladaId,
    String matchId,
    VolleyMatch Function(VolleyMatch) change,
  ) => _edit(
    peladaId,
    (p) => p.copyWith(
      matches: [
        for (final m in p.matches)
          if (m.id == matchId) change(m) else m,
      ],
    ),
  );

  /// Quem entra na próxima partida contra [stayingTeam] ("quem ganha fica").
  String? nextChallenger(String peladaId, String stayingTeam) {
    final p = state.pelada(peladaId);
    if (p == null) return null;
    return VolleyRanking.nextChallenger(p, stayingTeam: stayingTeam);
  }

  // ------------------------------------------------------------------ convite

  /// Ficha do jogador para o convite (presenças, vitórias e peladas).
  VolleyCard cardFor(String playerId) {
    final lines = VolleyRanking.byPelada(state.peladas, playerId);
    var matches = 0, wins = 0, losses = 0;
    for (final l in lines) {
      matches += l.wins + l.losses;
      wins += l.wins;
      losses += l.losses;
    }
    return VolleyCard(
      peladas: lines.length,
      matches: matches,
      wins: wins,
      losses: losses,
      // o link vai numa mensagem: as últimas peladas bastam
      history: [
        for (final l in lines.take(20))
          CardPelada(
            date: l.pelada.date,
            place: l.pelada.place,
            teamName: l.teamName,
            wins: l.wins,
            losses: l.losses,
          ),
      ],
    );
  }

  /// Convite do jogador [playerId]. Cria o segredo do convite na primeira vez
  /// e o reaproveita depois, para o link antigo continuar valendo.
  VolleyInvite? inviteFor(String playerId) {
    final player = state.player(playerId);
    if (player == null) return null;
    final token = player.inviteToken ?? _newToken();
    if (player.inviteToken == null || player.invitedAt == null) {
      _updatePlayer(
        playerId,
        (p) => p.copyWith(inviteToken: token, invitedAt: _now()),
      );
    }
    return VolleyInvite(
      playerId: playerId,
      token: token,
      playerName: player.name,
      organizer: state.organizer,
      card: cardFor(playerId),
      sentAt: _now(),
    );
  }

  /// Gera outro segredo: o link anterior deixa de valer (use quando o link
  /// cair em mãos erradas).
  VolleyInvite? resetInvite(String playerId) {
    final player = state.player(playerId);
    if (player == null) return null;
    final token = _newToken();
    _updatePlayer(
      playerId,
      (p) => VolleyPlayer(
        id: p.id,
        name: p.name,
        createdAt: p.createdAt,
        level: p.level,
        accountId: p.accountId,
        inviteToken: token,
        invitedAt: _now(),
        archived: p.archived,
      ),
    );
    return inviteFor(playerId);
  }

  String _newToken() => List.generate(
    4,
    (_) => _rnd.nextInt(1 << 24).toRadixString(36),
  ).join();

  /// Guarda no aparelho de quem abriu o link que ele é aquele jogador.
  ///
  /// Enquanto não existe conta, é só isso: o vínculo mora no armazenamento
  /// deste aparelho. Quando o login chegar, a conta se liga a
  /// [VolleyLink.playerId] usando [VolleyLink.token], e o jogador reencontra
  /// as presenças e vitórias que já estavam no registro.
  void claimInvite(VolleyInvite invite) {
    final link = VolleyLink.fromInvite(invite, at: _now());
    _store.writeMap(volleyLinkKey, link.toJson());
    emit(
      VolleyState(
        players: state.players,
        peladas: state.peladas,
        link: link,
        organizer: state.organizer,
      ),
    );
  }

  void clearLink() {
    _store.remove(volleyLinkKey);
    emit(
      VolleyState(
        players: state.players,
        peladas: state.peladas,
        organizer: state.organizer,
      ),
    );
  }
}

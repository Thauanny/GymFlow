import '../../../core/utils/format.dart';
import '../../../domain/volley/volley_ranking.dart';
import '../../../models/volley.dart';

/// Texto dos times para mandar no grupo.
String teamsShareText(Pelada pelada) {
  final b = StringBuffer()
    ..writeln('🏐 Vôlei · ${formatDate(pelada.date)}')
    ..writeln(
      '${pelada.mode.label} · ${pelada.teamSize}x${pelada.teamSize}'
      '${pelada.place.isEmpty ? '' : ' · ${pelada.place}'}',
    );
  for (final team in pelada.teams) {
    b
      ..writeln()
      ..writeln('*${team.name}*');
    for (final id in team.playerIds) {
      b.writeln('• ${pelada.participant(id)?.name ?? 'Jogador'}');
    }
  }
  if (pelada.reserves.isNotEmpty) {
    b
      ..writeln()
      ..writeln('*Reservas*');
    for (final id in pelada.reserves) {
      b.writeln('• ${pelada.participant(id)?.name ?? 'Jogador'}');
    }
  }
  // O nível de cada um não entra: só o organizador vê.
  return b.toString().trimRight();
}

/// Texto do ranking do dia.
String rankingShareText(Pelada pelada) {
  final table = VolleyRanking.ofDay(pelada);
  final b = StringBuffer()
    ..writeln('🏐 Ranking · ${formatDate(pelada.date)}');
  var position = 1;
  for (final s in table) {
    if (s.played == 0) continue;
    final medal = switch (position) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => '$positionº',
    };
    b.writeln(
      '$medal ${pelada.teamName(s.teamId)} — ${s.wins}V ${s.losses}D · '
      'sets ${_signed(s.setDiff)} · pontos ${_signed(s.pointDiff)}',
    );
    position++;
  }
  if (position == 1) b.writeln('Ainda sem partidas.');
  return b.toString().trimRight();
}

/// Times, partidas e ranking numa mensagem só.
String peladaShareText(Pelada pelada) {
  final b = StringBuffer(teamsShareText(pelada));
  final played = pelada.playedMatches;
  if (played.isNotEmpty) {
    b
      ..writeln()
      ..writeln()
      ..writeln('*Partidas*');
    for (final m in played) {
      final sets = [
        for (final s in m.sets)
          '${s.scoreOf(m.teamAId)}x${s.scoreOf(m.teamBId)}',
      ].join(' · ');
      b.writeln(
        '${pelada.teamName(m.teamAId)} $sets ${pelada.teamName(m.teamBId)}'
        '${m.status == MatchStatus.wo ? ' (W.O.)' : ''}',
      );
    }
    b
      ..writeln()
      ..writeln(rankingShareText(pelada));
  }
  return b.toString().trimRight();
}

String _signed(int v) => v > 0 ? '+$v' : '$v';

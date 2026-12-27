import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/core/theme/app_theme.dart';
import 'package:gymflow/data/volley/volley_invite.dart';
import 'package:gymflow/models/volley.dart';
import 'package:gymflow/state/app_dependencies.dart';
import 'package:gymflow/ui/features/volley/invite_claim_page.dart';
import 'package:gymflow/ui/features/volley/pelada_page.dart';
import 'package:gymflow/ui/features/volley/player_card_page.dart';
import 'package:gymflow/ui/features/volley/scoreboard_page.dart';
import 'package:gymflow/ui/features/volley/teams_edit_page.dart';
import 'package:gymflow/ui/features/volley/volley_home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(AppDependencies d, Widget home) => d.provide(
  child: MaterialApp(theme: buildTheme(Brightness.light), home: home),
);

Future<AppDependencies> deps() async {
  SharedPreferences.setMockInitialValues({});
  return AppDependencies.create();
}

/// Pelada com times prontos, direto pelo cubit (a tela só mostra).
Pelada ready(AppDependencies d, {int players = 8}) {
  final pelada = d.volley.createPelada(
    date: DateTime(2026, 12, 27),
    place: 'Praia',
    mode: VolleyMode.areia,
  );
  d.volley.addParticipants(pelada.id, [
    for (var i = 0; i < players; i++) d.volley.addPlayer('Jogador $i').id,
  ]);
  d.volley.generateTeams(pelada.id);
  return d.volley.state.pelada(pelada.id)!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Tela alta: as seções da pelada são longas.
  void sized(WidgetTester t, {Size size = const Size(430, 2400)}) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('tela inicial cria a pelada e abre a dela', (tester) async {
    sized(tester);
    final d = (await tester.runAsync(deps))!;
    await tester.pumpWidget(app(d, const VolleyHomePage()));
    expect(find.text('Nova pelada'), findsOneWidget);

    await tester.tap(find.text('Nova pelada'));
    await tester.pumpAndSettle();
    expect(find.text('Areia'), findsOneWidget);
    expect(find.text('4x4'), findsOneWidget);

    await tester.tap(find.text('Criar pelada'));
    await tester.pumpAndSettle();

    expect(d.volley.state.peladas, hasLength(1));
    expect(d.volley.state.peladas.single.mode, VolleyMode.areia);
    expect(d.volley.state.peladas.single.teamSize, 4);
    // já abriu a pelada criada
    expect(find.text('PARTICIPANTES'), findsOneWidget);
  });

  testWidgets('a lista mostra as peladas anteriores e as ainda abertas', (
    tester,
  ) async {
    sized(tester);
    final d = (await tester.runAsync(deps))!;
    final velha = d.volley.createPelada(
      date: DateTime(2026, 12, 1),
      place: 'Clube',
      mode: VolleyMode.quadra,
    );
    final hoje = ready(d);
    d.volley.finishPelada(velha.id);

    await tester.pumpWidget(app(d, const VolleyHomePage()));
    await tester.pump();
    expect(find.text('PELADA DE HOJE'), findsOneWidget);
    expect(find.text('HISTÓRICO'), findsOneWidget);
    expect(find.text('27/12/2026'), findsOneWidget);
    expect(find.text('01/12/2026'), findsOneWidget);

    // uma pelada antiga que ficou aberta não some da lista
    d.volley.reopenPelada(velha.id);
    await tester.pumpWidget(app(d, const VolleyHomePage()));
    await tester.pump();
    expect(find.text('01/12/2026'), findsOneWidget);
    expect(d.volley.state.openPelada!.id, hoje.id);
  });

  testWidgets('com os times montados a pelada mostra só o resumo e o jogo', (
    tester,
  ) async {
    sized(tester);
    final d = (await tester.runAsync(deps))!;
    final pelada = ready(d, players: 10);
    await tester.pumpWidget(app(d, PeladaPage(peladaId: pelada.id)));
    await tester.pumpAndSettle();

    // resumo compacto no lugar do cadastro
    expect(find.text('TIMES DO DIA'), findsOneWidget);
    expect(find.textContaining('2 times'), findsOneWidget);
    expect(find.textContaining('2 reservas'), findsOneWidget);
    expect(find.text('PARTIDAS'), findsOneWidget);
    expect(find.text('RANKING DO DIA'), findsOneWidget);
    // a listagem de participantes e a força dos times saíram da tela
    expect(find.text('PARTICIPANTES'), findsNothing);
    expect(find.textContaining('força'), findsNothing);
    // mas os nomes de quem joga em cada time continuam à vista
    expect(find.textContaining('Jogador 0'), findsOneWidget);
  });

  testWidgets('"Editar times" abre o cadastro completo em outra tela', (
    tester,
  ) async {
    sized(tester);
    final d = (await tester.runAsync(deps))!;
    final pelada = ready(d, players: 10);
    await tester.pumpWidget(app(d, PeladaPage(peladaId: pelada.id)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Editar times'));
    await tester.pumpAndSettle();

    expect(find.byType(TeamsEditPage), findsOneWidget);
    expect(find.text('PARTICIPANTES'), findsOneWidget);
    expect(find.text('TIMES'), findsOneWidget);
    expect(find.text('RESERVAS'), findsOneWidget);
    // força de cada time à vista
    expect(find.textContaining('força'), findsNWidgets(2));

    await tester.tap(find.text('Pronto'));
    await tester.pumpAndSettle();
    expect(find.byType(TeamsEditPage), findsNothing);
    expect(find.text('TIMES DO DIA'), findsOneWidget);
  });

  testWidgets('pelada nova começa no cadastro, com as etapas 2 e 3', (
    tester,
  ) async {
    sized(tester);
    final d = (await tester.runAsync(deps))!;
    final pelada = d.volley.createPelada(
      date: DateTime(2026, 12, 27),
      place: 'Praia',
      mode: VolleyMode.areia,
    );
    await tester.pumpWidget(app(d, PeladaPage(peladaId: pelada.id)));
    await tester.pumpAndSettle();

    expect(find.text('PARTICIPANTES'), findsOneWidget);
    expect(find.text('TIMES'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // número da etapa
    expect(find.text('3'), findsOneWidget);
    // partidas e ranking só aparecem depois que os times saem
    expect(find.text('PARTIDAS'), findsNothing);
    expect(find.text('RANKING DO DIA'), findsNothing);
  });

  testWidgets('placar: marca ponto, desfaz e indica o saque', (tester) async {
    sized(tester, size: const Size(800, 400));
    final d = (await tester.runAsync(deps))!;
    final pelada = ready(d);
    final teams = pelada.teams;
    final match = d.volley.startMatch(
      pelada.id,
      teamAId: teams[0].id,
      teamBId: teams[1].id,
      config: const MatchConfig(sets: 1, pointsPerSet: 3),
    )!;
    await tester.pumpWidget(
      app(d, ScoreboardPage(peladaId: pelada.id, matchId: match.id)),
    );
    await tester.pumpAndSettle();

    expect(find.text('SAQUE'), findsOneWidget); // quem começa sacando
    await tester.tap(find.text(teams[1].name.toUpperCase()));
    await tester.pumpAndSettle();
    expect(
      d.volley.state.pelada(pelada.id)!.liveMatch!.openSet!.scoreOf(teams[1].id),
      1,
    );

    await tester.tap(find.byTooltip('Desfazer ponto'));
    await tester.pumpAndSettle();
    expect(
      d.volley.state.pelada(pelada.id)!.liveMatch!.openSet!.points,
      isEmpty,
    );
  });

  testWidgets('placar encerra a partida e oferece a revanche', (tester) async {
    sized(tester, size: const Size(800, 480));
    final d = (await tester.runAsync(deps))!;
    final pelada = ready(d);
    final teams = pelada.teams;
    final match = d.volley.startMatch(
      pelada.id,
      teamAId: teams[0].id,
      teamBId: teams[1].id,
      config: const MatchConfig(sets: 1, pointsPerSet: 2),
    )!;
    await tester.pumpWidget(
      app(d, ScoreboardPage(peladaId: pelada.id, matchId: match.id)),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text(teams[0].name.toUpperCase()));
      await tester.pumpAndSettle();
    }
    expect(
      d.volley.state.pelada(pelada.id)!.matches.single.status,
      MatchStatus.done,
    );
    expect(find.textContaining('venceu'), findsOneWidget);
    expect(find.text('Revanche'), findsOneWidget);
  });

  testWidgets('o jogador abre o convite e guarda a ficha no aparelho', (
    tester,
  ) async {
    sized(tester);
    final d = (await tester.runAsync(deps))!;
    final invite = VolleyInvite(
      playerId: 'p1',
      token: 'segredo',
      playerName: 'Maria',
      organizer: 'Raquel',
      sentAt: DateTime(2026, 12, 20),
      card: const VolleyCard(peladas: 4, matches: 6, wins: 5, losses: 1),
    );
    await tester.pumpWidget(app(d, InviteClaimPage(invite: invite)));
    await tester.pumpAndSettle();

    expect(find.text('MARIA'), findsOneWidget);
    expect(find.textContaining('Raquel'), findsOneWidget);
    expect(find.text('4'), findsOneWidget); // presenças

    await tester.tap(find.text('Sou Maria'));
    // sem pumpAndSettle: o aviso no topo tem tempo próprio
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(d.volley.state.link!.playerId, 'p1');
    expect(d.volley.state.link!.token, 'segredo');
    expect(find.byType(PlayerCardPage), findsOneWidget);
    expect(find.textContaining('83%'), findsOneWidget); // aproveitamento
    await tester.pump(const Duration(seconds: 4)); // deixa o aviso sumir
  });
}

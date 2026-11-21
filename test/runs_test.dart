import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/core/theme/app_theme.dart';
import 'package:gymflow/data/backup/backup_service.dart';
import 'package:gymflow/domain/running/interval_runner.dart';
import 'package:gymflow/domain/running/run_plans.dart';
import 'package:gymflow/models/run.dart';
import 'package:gymflow/state/app_dependencies.dart';
import 'package:gymflow/ui/features/running/run_session_page.dart';
import 'package:gymflow/ui/features/running/running_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

RunEntry run(String id, DateTime d, double km, int sec) =>
    RunEntry(id: id, date: d, km: km, seconds: sec);

Widget app(AppDependencies d, Widget home) => d.provide(
  child: MaterialApp(theme: buildTheme(Brightness.light), home: home),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppDependencies> deps() async {
    SharedPreferences.setMockInitialValues({});
    return AppDependencies.create();
  }

  group('RunsCubit', () {
    test('guarda, ordena, entra no calendário e some ao apagar', () async {
      final d = await deps();
      final now = DateTime.now();
      d.runs.add(run('a', now.subtract(const Duration(days: 1)), 5, 1800));
      d.runs.add(run('b', now, 3, 1000));
      expect(d.runs.state.runs.map((r) => r.id), ['b', 'a']);
      // conta como dia treinado (constância)
      expect(d.progress.state.trainedOn(now), isTrue);
      expect(d.progress.state.logs, hasLength(2));

      d.runs.delete('b');
      expect(d.runs.state.runs.map((r) => r.id), ['a']);
      expect(d.progress.state.logs, hasLength(1));

      // volta igual depois de recarregar do armazenamento
      d.runs.load();
      expect(d.runs.state.runs.single.km, 5);
    });

    test('estatísticas da semana e melhor ritmo', () async {
      final d = await deps();
      final now = DateTime.now();
      d.runs.add(run('a', now, 5, 1500)); // 5:00/km
      d.runs.add(run('b', now, 3, 1080)); // 6:00/km
      d.runs.add(run('c', now.subtract(const Duration(days: 20)), 10, 3300));
      final s = d.runs.state;
      expect(s.weekKm, closeTo(8, .001));
      expect(s.inWeek(now), hasLength(2));
      expect(s.bestPace, 300);
      expect(s.longestKm, 10);
      expect(s.weeklyKm(4).last, closeTo(8, .001));
      expect(s.weeklyKm(4).length, 4);
    });

    test('plano: escolher, concluir sessões em ordem e trocar zera', () async {
      final d = await deps();
      d.runs.selectPlan('c25k');
      expect(d.runs.state.nextSession, 0);
      d.runs.add(run('a', DateTime.now(), 2, 1800), planSession: 0);
      expect(d.runs.state.doneSessions, {0});
      expect(d.runs.state.nextSession, 1);
      d.runs.load();
      expect(d.runs.state.planId, 'c25k');
      expect(d.runs.state.nextSession, 1);
      d.runs.selectPlan('k10');
      expect(d.runs.state.doneSessions, isEmpty);
      d.runs.clearPlan();
      expect(d.runs.state.plan, isNull);
    });

    test('entram no backup e voltam na restauração', () async {
      final d = await deps();
      expect(backupKeys, containsAll(['runs', 'run_plan']));
      d.runs.add(run('a', DateTime.now(), 4, 1500));
      final file = d.backup.export();
      d.runs.delete('a');
      expect(d.runs.state.runs, isEmpty);
      await d.backup.import(file);
      expect(d.runs.state.runs.single.km, 4);
    });

    test('só correr já faz o aviso de backup valer a pena', () async {
      final d = await deps();
      expect(d.backup.reminder.value, isFalse);
      d.runs.add(run('a', DateTime.now(), 4, 1500));
      expect(d.backup.reminder.value, isTrue);
    });
  });

  group('telas', () {
    testWidgets('registrar corrida à mão aparece no histórico', (t) async {
      t.view.physicalSize = const Size(430, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = (await t.runAsync(deps))!;
      await t.pumpWidget(app(d, const Scaffold(body: RunningPage())));
      await t.pump();
      expect(find.textContaining('Nenhuma corrida ainda'), findsOneWidget);

      await t.tap(find.text('Registrar'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.enterText(
        find.widgetWithText(TextField, 'Distância (km)'),
        '5,2',
      );
      await t.enterText(find.widgetWithText(TextField, 'Tempo'), '28:45');
      await t.pump();
      expect(find.text('Ritmo médio: 5:32 /km'), findsOneWidget);
      await t.tap(find.text('Salvar corrida').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));

      expect(d.runs.state.runs.single.km, 5.2);
      expect(d.runs.state.runs.single.seconds, 1725);
      expect(find.text('5,20 km · 28:45'), findsOneWidget);
    });

    testWidgets('sem km/tempo válidos não salva', (t) async {
      t.view.physicalSize = const Size(430, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = (await t.runAsync(deps))!;
      await t.pumpWidget(app(d, const Scaffold(body: RunningPage())));
      await t.pump();
      await t.tap(find.text('Registrar'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('Salvar corrida').last);
      await t.pump();
      expect(d.runs.state.runs, isEmpty);
      expect(find.textContaining('Informe a distância'), findsOneWidget);
      await t.pump(const Duration(seconds: 6)); // some o aviso
    });

    testWidgets('sessão guiada: troca de trecho, fim e salvar marca o plano', (
      t,
    ) async {
      t.view.physicalSize = const Size(430, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = (await t.runAsync(deps))!;
      d.runs.selectPlan('c25k');
      var clock = DateTime(2026, 11, 4, 7);
      const session = PlanSession(1, 1, 'curta', [
        Segment(SegmentKind.run, 2),
        Segment(SegmentKind.walk, 2),
      ]);
      await t.pumpWidget(
        app(
          d,
          RunSessionPage(
            session: session,
            sessionIndex: 0,
            useGps: false,
            clock: () => clock,
          ),
        ),
      );
      await t.pump();
      expect(find.text('Começar'), findsOneWidget);
      await t.tap(find.text('Começar'));
      await t.pump();
      expect(find.text('CORRA'), findsOneWidget);

      clock = clock.add(const Duration(seconds: 3));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('CAMINHE'), findsOneWidget);

      clock = clock.add(const Duration(seconds: 2)); // passou de 4 s: acabou
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 600));
      // abre a tela de salvar com o tempo já preenchido
      expect(find.text('Salvar corrida'), findsWidgets);
      await t.enterText(find.widgetWithText(TextField, 'Distância (km)'), '1');
      await t.pump();
      await t.tap(find.text('Salvar corrida').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));

      expect(d.runs.state.runs, hasLength(1));
      expect(d.runs.state.runs.single.source, 'timer');
      expect(d.runs.state.doneSessions, {0});
    });

    testWidgets('pausar para o relógio', (t) async {
      t.view.physicalSize = const Size(430, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = (await t.runAsync(deps))!;
      var clock = DateTime(2026, 11, 4, 7);
      await t.pumpWidget(
        app(d, RunSessionPage(useGps: false, clock: () => clock)),
      );
      await t.tap(find.text('Começar'));
      await t.pump();
      clock = clock.add(const Duration(seconds: 10));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('0:10'), findsOneWidget);
      await t.tap(find.text('Pausar'));
      await t.pump();
      clock = clock.add(const Duration(seconds: 60)); // parado: não conta
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('0:10'), findsOneWidget);
      await t.tap(find.text('Continuar'));
      await t.pump();
      clock = clock.add(const Duration(seconds: 5));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('0:15'), findsOneWidget);
    });

    testWidgets('aba cheia cabe em 320 px (plano, semana e histórico)', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 2200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = (await t.runAsync(deps))!;
      d.runs.selectPlan('c25k');
      final now = DateTime.now();
      for (var i = 0; i < 5; i++) {
        d.runs.add(
          RunEntry(
            id: 'r$i',
            date: now.subtract(Duration(days: i * 3)),
            km: 5.2 + i,
            seconds: 1800 + i * 300,
            type: i.isEven ? 'long' : 'interval',
            source: 'gps',
          ),
        );
      }
      await t.pumpWidget(app(d, const Scaffold(body: RunningPage())));
      await t.pump();
      expect(find.text('ESTA SEMANA'), findsOneWidget);
      expect(find.text('Começar treino'), findsOneWidget);
      expect(find.textContaining('km · '), findsWidgets);
    });

    testWidgets('travar a tela: toques não passam e destrava segurando', (
      t,
    ) async {
      t.view.physicalSize = const Size(430, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = (await t.runAsync(deps))!;
      var clock = DateTime(2026, 11, 4, 7);
      await t.pumpWidget(
        app(d, RunSessionPage(useGps: false, clock: () => clock)),
      );
      await t.tap(find.text('Começar'));
      await t.pump();
      expect(find.text('Segure para destravar'), findsNothing);

      await t.tap(find.text('Travar tela'));
      await t.pump();
      expect(find.text('Segure para destravar'), findsOneWidget);

      // tocar onde ficava "Pausar" não faz nada
      await t.tap(find.text('Pausar'), warnIfMissed: false);
      await t.pump();
      expect(find.text('Continuar'), findsNothing);

      // soltar antes da hora não destrava
      final unlock = find.byIcon(Icons.lock_open_rounded);
      var g = await t.startGesture(t.getCenter(unlock));
      await t.pump(const Duration(milliseconds: 500));
      await g.up();
      await t.pump();
      expect(find.text('Segure para destravar'), findsOneWidget);

      // segurar o tempo todo destrava
      g = await t.startGesture(t.getCenter(unlock));
      await t.pump(); // o relógio da animação começa no primeiro quadro
      await t.pump(const Duration(milliseconds: 1700));
      await g.up();
      await t.pump();
      expect(find.text('Segure para destravar'), findsNothing);
      expect(find.text('Pausar'), findsOneWidget);
    });
  });
}

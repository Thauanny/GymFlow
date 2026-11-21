import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/core/theme/app_theme.dart';
import 'package:gymflow/domain/running/geo.dart';
import 'package:gymflow/domain/running/run_text.dart';
import 'package:gymflow/models/run.dart';
import 'package:gymflow/state/app_dependencies.dart';
import 'package:gymflow/state/runs_cubit.dart';
import 'package:gymflow/ui/features/running/route_map.dart';
import 'package:gymflow/ui/features/running/run_history.dart';
import 'package:gymflow/ui/features/running/run_session_page.dart';
import 'package:gymflow/ui/features/running/running_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ~1 m de latitude.
const _m = 1 / 110540;

GeoFix fix(double northM, int sec, {double acc = 5}) =>
    GeoFix(-23.55 + northM * _m, -46.63, acc, sec * 1000);

Widget app(AppDependencies d, Widget home) => d.provide(
  child: MaterialApp(theme: buildTheme(Brightness.light), home: home),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('rastreador', () {
    test('GPS parado (tela apagada): soma em linha reta e marca o trecho', () {
      final t = RunTracker()
        ..add(fix(0, 0))
        ..add(fix(15, 5))
        ..add(fix(30, 10));
      // 5 min sem leitura, 600 m adiante (2 m/s: possível a pé)
      expect(t.add(fix(630, 310)), isTrue);
      expect(t.distanceM, closeTo(630, 6.3));
      expect(t.points.last.gap, isTrue);
      expect(t.lastGap!.$1, 300000);
      // e segue normal depois
      expect(t.add(fix(645, 315)), isTrue);
      expect(t.points.last.gap, isFalse);
    });

    test('salto impossível depois do buraco não trava a corrida', () {
      final t = RunTracker()
        ..add(fix(0, 0))
        ..add(fix(20, 5));
      // 2 min depois, 5 km adiante (carro?): não soma, mas recomeça daqui
      expect(t.add(fix(5020, 125)), isTrue);
      expect(t.distanceM, closeTo(20, 2));
      expect(t.lastGap!.$2, 0);
      // antes da correção, toda leitura seguinte era rejeitada como "salto"
      expect(t.add(fix(5035, 130)), isTrue);
      expect(t.distanceM, closeTo(35, 3));
    });

    test('pausar: o próximo ponto abre um trecho novo sem somar', () {
      final t = RunTracker()
        ..add(fix(0, 0))
        ..add(fix(20, 5))
        ..pause()
        ..add(fix(200, 60));
      expect(t.distanceM, closeTo(20, 2));
      expect(t.points.last.gap, isTrue);
    });

    test('salvar e restaurar no meio da corrida', () {
      final t = RunTracker()
        ..add(fix(0, 0))
        ..add(fix(20, 5));
      final back = RunTracker.fromJson(t.toJson());
      expect(back.distanceM, t.distanceM);
      expect(back.points, hasLength(2));
      // continua do último ponto (não recomeça do zero)
      back.add(fix(40, 10));
      expect(back.distanceM, closeTo(40, 3));
    });
  });

  group('simplificação do trajeto', () {
    test('reta vira 2 pontos, curva e interrupção ficam', () {
      final pts = [
        for (var i = 0; i < 500; i++) RoutePoint(-23.55 + i * 2 * _m, -46.63),
        // esquina: vira para leste
        for (var i = 1; i < 500; i++)
          RoutePoint(-23.55 + 998 * _m, -46.63 + i * 2 * _m),
        // trecho depois de pausar
        RoutePoint(-23.54, -46.62, gap: true),
        RoutePoint(-23.539, -46.62),
      ];
      final s = simplifyRoute(pts, max: 50);
      expect(s.length, lessThanOrEqualTo(50));
      expect(s.first, pts.first);
      expect(s.where((p) => p.gap), hasLength(1));
      // a esquina continua no desenho
      expect(
        s.any((p) => (p.lat - pts[499].lat).abs() < 3 * _m && p.lng == -46.63),
        isTrue,
      );
    });
  });

  group('parciais', () {
    test('interpola o momento exato de cada km', () {
      expect(newSplits([], (900, 270), (1100, 330)), [300]);
      // pulou dois km de uma vez (volta do GPS parado)
      expect(newSplits([300], (1500, 450), (3500, 1050)), [600, 900]);
      expect(newSplits([300], (1500, 450), (1600, 480)), isEmpty);
    });

    test('aviso falado em português', () {
      expect(
        splitSpeech(1, 342),
        '1 quilômetro. Ritmo: 5 minutos e 42 segundos.',
      );
      expect(splitSpeech(3, 300), '3 quilômetros. Ritmo: 5 minutos.');
    });

    test('corrida guarda parciais e trechos sem GPS', () {
      final r = RunEntry(
        id: 'x',
        date: DateTime(2026, 11, 4),
        km: 2.1,
        seconds: 700,
        splits: [320, 650],
        route: [RoutePoint(1, 2), RoutePoint(3, 4, gap: true)],
      );
      final back = RunEntry.fromJson(r.toJson());
      expect(back.splits, [320, 650]);
      expect(back.splitSeconds, [320, 330]);
      expect(back.route.map((p) => p.gap), [false, true]);
      expect(runToText(back), contains('km 1 5:20 · km 2 5:30'));
    });
  });

  group('ocorrências', () {
    test('ficam salvas na corrida e viram texto claro', () {
      final r = RunEntry(
        id: 'x',
        date: DateTime(2026, 11, 4),
        km: 3,
        seconds: 1200,
        events: const [
          RunEvent(RunEvent.gpsGap, 610, 180, meters: 450),
          RunEvent(RunEvent.gpsGap, 900, 40),
          RunEvent(RunEvent.offline, 300, 120),
        ],
      );
      final back = RunEntry.fromJson(r.toJson());
      expect(back.events.map((e) => e.kind), [
        RunEvent.gpsGap,
        RunEvent.gpsGap,
        RunEvent.offline,
      ]);
      expect(
        runEventText(back.events[0]),
        'GPS parado por 3 min (aos 10:10), por tela apagada ou outro app '
        'aberto: o trecho de 0,45 km entrou em linha reta.',
      );
      expect(runEventText(back.events[1]), contains('40 s'));
      expect(runEventText(back.events[1]), contains('ficou fora da distância'));
      expect(
        runEventText(back.events[2]),
        startsWith('Sem internet por 2 min'),
      );
    });
  });

  group('telas', () {
    Future<AppDependencies> deps() async {
      SharedPreferences.setMockInitialValues({});
      return AppDependencies.create();
    }

    void bigView(WidgetTester t) {
      t.view.physicalSize = const Size(430, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    testWidgets('corrida em andamento fica gravada a cada poucos segundos', (
      t,
    ) async {
      bigView(t);
      final d = (await t.runAsync(deps))!;
      var clock = DateTime(2026, 11, 4, 7);
      await t.pumpWidget(
        app(d, RunSessionPage(useGps: false, clock: () => clock)),
      );
      await t.tap(find.text('Começar'));
      await t.pump();
      expect(d.runs.liveRun, isNotNull);
      clock = clock.add(const Duration(seconds: 12));
      await t.pump(const Duration(milliseconds: 300));
      final live = d.runs.liveRun!;
      expect(live['since'], isNotNull); // estava correndo
      expect(d.store.getString(liveRunKey), isNotNull);
    });

    testWidgets('aba Corrida oferece continuar; descartar some com o aviso', (
      t,
    ) async {
      bigView(t);
      final d = (await t.runAsync(deps))!;
      d.runs.saveLive({
        'acc': 65000,
        'gps': true,
        'tr': {'d': 1230.0, 'p': []},
      });
      await t.pumpWidget(app(d, const Scaffold(body: RunningPage())));
      await t.pump();
      expect(find.text('CORRIDA EM ANDAMENTO'), findsOneWidget);
      expect(find.textContaining('1,23 km'), findsOneWidget);
      await t.tap(find.text('Descartar'));
      await t.pump();
      expect(find.text('CORRIDA EM ANDAMENTO'), findsNothing);
      expect(d.runs.liveRun, isNull);
    });

    testWidgets('continuar: volta pausada com o tempo e salva no fim', (
      t,
    ) async {
      bigView(t);
      final d = (await t.runAsync(deps))!;
      final clock = DateTime(2026, 11, 4, 7);
      final saved = {
        'acc': 65000, // 1:05 corridos antes de o navegador fechar
        'gps': false,
        'tr': {'d': 0.0, 'p': []},
        'sp': <int>[],
      };
      d.runs.saveLive(saved);
      await t.pumpWidget(
        app(d, RunSessionPage(restore: saved, clock: () => clock)),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('1:05'), findsOneWidget);
      expect(find.text('Continuar'), findsOneWidget); // voltou pausada
      await t.tap(find.text('Finalizar'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.enterText(find.widgetWithText(TextField, 'Distância (km)'), '1');
      await t.tap(find.text('Salvar corrida').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(d.runs.state.runs.single.seconds, 65);
      expect(d.runs.liveRun, isNull);
    });

    testWidgets('com GPS: mapa ao vivo cabe num celular pequeno', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = (await t.runAsync(deps))!;
      await t.pumpWidget(
        app(d, RunSessionPage(useGps: true, clock: () => DateTime(2026))),
      );
      await t.tap(find.text('Começar'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(RouteMap), findsOneWidget);
      expect(find.text('ritmo agora'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('histórico: detalhe com mapa e parciais', (t) async {
      bigView(t);
      final d = (await t.runAsync(deps))!;
      d.runs.add(
        RunEntry(
          id: 'g',
          date: DateTime.now(),
          km: 2.05,
          seconds: 640,
          source: 'gps',
          splits: const [310, 625],
          route: [
            for (var i = 0; i < 20; i++) RoutePoint(-23.55 + i * .0009, -46.63),
          ],
        ),
      );
      await t.pumpWidget(app(d, const Scaffold(body: RunningPage())));
      await t.pump();
      // a linha do histórico (o resumo da semana também mostra 2,05)
      await t.tap(find.textContaining('2,05 km ·'));
      await t.pumpAndSettle();
      expect(find.byType(RouteMap), findsOneWidget);
      expect(find.text('PARCIAIS'), findsOneWidget);
      expect(find.text('5:15 /km'), findsOneWidget);
    });

    testWidgets('mapa ao vivo: sem posição não mostra o planeta', (t) async {
      bigView(t);
      Widget map(RoutePoint? here) => MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: RouteMap(const [], current: here, live: true)),
      );
      await t.pumpWidget(map(null));
      expect(find.text('Procurando sua localização…'), findsOneWidget);
      // primeira leitura (mesmo imprecisa, sem entrar no trajeto): já na rua
      await t.pumpWidget(map(const RoutePoint(-23.55, -46.63)));
      await t.pump();
      expect(find.text('Procurando sua localização…'), findsNothing);
      final fm = t.widget<FlutterMap>(find.byType(FlutterMap));
      expect(fm.options.initialZoom, 17);
      expect(fm.options.initialCenter.latitude, -23.55);
    });

    testWidgets('histórico: ocorrências aparecem no detalhe', (t) async {
      bigView(t);
      final d = (await t.runAsync(deps))!;
      d.runs.add(
        RunEntry(
          id: 'e',
          date: DateTime.now(),
          km: 1.5,
          seconds: 600,
          source: 'gps',
          events: const [RunEvent(RunEvent.gpsGap, 120, 200, meters: 300)],
        ),
      );
      await t.pumpWidget(app(d, const Scaffold(body: RunningPage())));
      await t.pump();
      await t.tap(find.textContaining('1,50 km ·'));
      await t.pumpAndSettle();
      expect(find.text('OCORRÊNCIAS'), findsOneWidget);
      expect(find.textContaining('GPS parado por 3 min'), findsOneWidget);
    });

    testWidgets('detalhe mostra as parciais', (t) async {
      bigView(t);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(body: SplitsTable([320, 300, 340])),
        ),
      );
      expect(find.text('km 2'), findsOneWidget);
      expect(find.text('5:00 /km'), findsOneWidget);
    });
  });
}

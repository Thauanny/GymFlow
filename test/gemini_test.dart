import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/ai/gemini/gemini_client.dart';
import 'package:gymflow/ai/gemini/gemini_errors.dart';
import 'package:gymflow/ai/gemini/gemini_settings.dart';
import 'package:gymflow/ai/gemini/gemini_thinking.dart';
import 'package:gymflow/ai/gemini/model_chain.dart';
import 'package:gymflow/ai/gemini/quota.dart';
import 'package:gymflow/ai/gemini/retry.dart';
import 'package:gymflow/ai/gemini_curator.dart';
import 'package:gymflow/ai/gemini_ranker.dart';
import 'package:gymflow/data/backup/backup_service.dart';
import 'package:gymflow/data/equipment/equipment_catalog.dart';
import 'package:gymflow/data/storage/key_value_store.dart';
import 'package:gymflow/domain/training/day_template.dart';
import 'package:gymflow/domain/training/training_profile.dart';
import 'package:gymflow/domain/training/workout_generator.dart';
import 'package:gymflow/models/day_focus.dart';
import 'package:gymflow/models/exercise.dart';
import 'package:gymflow/models/plan_item.dart';
import 'package:gymflow/models/workout.dart';
import 'package:gymflow/state/app_dependencies.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _noSleep(Duration _) async {}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response _quota({String delay = '', bool daily = false}) => _json({
  'error': {
    'code': 429,
    'message': daily
        ? 'Quota exceeded for metric: generate_content_free_tier_requests, limit: PerDay'
        : 'Quota exceeded per minute',
    'details': [
      if (delay.isNotEmpty)
        {
          '@type': 'type.googleapis.com/google.rpc.RetryInfo',
          'retryDelay': delay,
        },
    ],
  },
}, 429);

http.Response _answer(Object json) => _json({
  'candidates': [
    {
      'content': {
        'parts': [
          {'text': jsonEncode(json)},
        ],
      },
    },
  ],
});

String _model(http.Request r) =>
    RegExp(r'/models/([^/:]+)').firstMatch(r.url.path)!.group(1)!;

Exercise _ex(String id, String muscle, {String mechanic = 'compound'}) =>
    Exercise.fromJson({
      'id': id,
      'name': id.replaceAll('_', ' '),
      'level': 'beginner',
      'category': 'strength',
      'equipment': 'dumbbell',
      'mechanic': mechanic,
      'primaryMuscles': [muscle],
    });

GeneratedDay _day(int weekday, List<List<Exercise>> slots) => GeneratedDay(
  Workout('w$weekday', 'dia', [
    for (final s in slots) PlanItem(s.first.id, 4, 10, restSec: 90),
  ]),
  {for (final s in slots) s.first.id: 'regra'},
  [
    for (final s in slots)
      SlotChoice(const Slot('chest', SlotRole.compound), s),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(ModelChain.reset);

  group('leitura do 429', () {
    test('lê retryDelay e diferencia limite por minuto de diário', () {
      expect(parseDuration('34s'), const Duration(seconds: 34));
      expect(parseDuration('1m2.5s'), const Duration(milliseconds: 62500));
      final minute = GeminiHttpException(429, _quota(delay: '12s').body);
      expect(shortRateLimitWait(minute), const Duration(seconds: 12));
      final daily = GeminiHttpException(429, _quota(daily: true).body);
      expect(shortRateLimitWait(daily), isNull);
      final now = DateTime.utc(2026, 11, 20, 12);
      // diário sem retryDelay: volta à meia-noite do Pacífico (08:00 UTC no inverno)
      expect(quotaResetAt(daily, now).toUtc(), DateTime.utc(2026, 11, 21, 8));
    });
  });

  group('retrying', () {
    test('refaz em 503 e espera o limite por minuto', () async {
      final waits = <Duration>[];
      var n = 0;
      final r = await retrying(() async {
        n++;
        if (n == 1) throw const GeminiHttpException(503, 'overloaded');
        if (n == 2) {
          throw GeminiHttpException(429, _quota(delay: '3s').body);
        }
        return 'ok';
      }, sleep: (d) async => waits.add(d));
      expect(r, 'ok');
      expect(waits, [const Duration(seconds: 2), const Duration(seconds: 4)]);
    });

    test('não refaz erro de chave (400) nem limite diário', () async {
      var n = 0;
      await expectLater(
        retrying(() async {
          n++;
          throw GeminiHttpException(429, _quota(daily: true).body);
        }, sleep: _noSleep),
        throwsA(isA<GeminiHttpException>()),
      );
      expect(n, 1);
    });
  });

  group('cadeia de modelos', () {
    test(
      'modelo no limite diário passa para o próximo e fica de fora',
      () async {
        final calls = <String>[];
        final client = GeminiClient(
          'k',
          sleep: _noSleep,
          client: MockClient((r) async {
            final m = _model(r);
            calls.add(m);
            if (m == 'gemini-flash-latest') return _quota(daily: true);
            return _answer({'ok': true});
          }),
        );
        expect(await client.generateJson(system: 's', user: 'u'), {'ok': true});
        expect(await client.generateJson(system: 's', user: 'u'), {'ok': true});
        // a 2ª chamada já vai direto para o que funciona
        expect(calls, [
          'gemini-flash-latest',
          'gemini-flash-lite-latest',
          'gemini-flash-lite-latest',
        ]);
      },
    );

    test('todos no limite: erro de cota com mensagem amigável', () async {
      final client = GeminiClient(
        'k',
        sleep: _noSleep,
        client: MockClient((r) async {
          if (r.method == 'GET') return _json({'models': []});
          return _quota(daily: true);
        }),
      );
      await expectLater(
        client.generateJson(system: 's', user: 'u'),
        throwsA(
          isA<GeminiQuotaException>().having(
            (e) => e.message,
            'message',
            contains('Limite grátis do Gemini'),
          ),
        ),
      );
    });

    test('formato de "pensamento" recusado: tenta o próximo', () async {
      final configs = <Object?>[];
      final client = GeminiClient(
        'k',
        sleep: _noSleep,
        client: MockClient((r) async {
          final t = jsonDecode(r.body)['generationConfig']['thinkingConfig'];
          configs.add(t);
          if (t?['thinkingLevel'] == 'minimal') {
            return _json({
              'error': {'message': 'thinking level not supported'},
            }, 400);
          }
          return _answer({'ok': 1});
        }),
      );
      await client.generateJson(system: 's', user: 'u');
      expect(configs, [
        {'thinkingLevel': 'minimal'},
        {'thinkingLevel': 'low'},
      ]);
    });
  });

  group('raciocínio', () {
    test('formato certo por versão e nível', () {
      expect(
        geminiThinkingOptions('gemini-2.5-flash', GeminiThinking.minimal),
        [
          {'thinkingBudget': 0},
          null,
        ],
      );
      expect(
        geminiThinkingOptions('gemini-2.5-pro', GeminiThinking.minimal).first,
        {'thinkingBudget': 128},
      );
      expect(
        geminiThinkingOptions('gemini-flash-latest', GeminiThinking.high).first,
        {'thinkingLevel': 'high'},
      );
      expect(
        geminiThinkingOptions('gemini-3-pro', GeminiThinking.minimal).first,
        {'thinkingLevel': 'low'},
      );
      expect(
        geminiThinkingOptions('gemini-flash-latest', GeminiThinking.auto),
        [null],
      );
    });

    test('o nível escolhido vai na chamada e fica salvo', () async {
      SharedPreferences.setMockInitialValues({});
      final store = MemoryStore();
      final cubit = GeminiSettingsCubit(store)..load();
      expect(cubit.state.thinking, GeminiThinking.minimal);
      await cubit.setThinking(GeminiThinking.medium);
      expect(GeminiSettingsCubit(store)..load(), isNotNull);
      final reloaded = GeminiSettingsCubit(store)..load();
      expect(reloaded.state.thinking, GeminiThinking.medium);

      Object? sent;
      final client = GeminiClient(
        'k',
        thinking: GeminiThinking.medium,
        sleep: _noSleep,
        client: MockClient((r) async {
          sent = jsonDecode(r.body)['generationConfig']['thinkingConfig'];
          return _answer({'ok': 1});
        }),
      );
      await client.generateJson(system: 's', user: 'u');
      expect(sent, {'thinkingLevel': 'medium'});
    });
  });

  group('embeddings', () {
    test('usa o cache: 2ª geração só embeda o objetivo', () async {
      var docs = 0, queries = 0;
      final client = GeminiClient(
        'k',
        sleep: _noSleep,
        client: MockClient((r) async {
          final reqs = jsonDecode(r.body)['requests'] as List;
          final query = reqs.first['taskType'] == 'RETRIEVAL_QUERY';
          query ? queries++ : docs += reqs.length;
          return _json({
            'embeddings': [
              for (final q in reqs)
                {
                  'values':
                      (q['content']['parts'][0]['text'] as String).contains(
                        'glutes',
                      )
                      ? [1.0, 0.0]
                      : query
                      ? [1.0, 0.1]
                      : [0.0, 1.0],
                },
            ],
          });
        }),
      );
      final store = MemoryStore();
      final pool = [_ex('Hip_Thrust', 'glutes'), _ex('Bench_Press', 'chest')];
      final ranker = GeminiRanker(() => client, store);
      final s = await ranker.scores('fortalecer bumbum', pool);
      expect(s['Hip_Thrust'], 1);
      expect(s['Bench_Press'], 0);
      // novo ranqueador lê os vetores salvos no aparelho
      await GeminiRanker(() => client, store).scores('glúteo', pool);
      expect(docs, 2);
      expect(queries, 2);
    });

    test('falha no Gemini: usa as palavras-chave e avisa', () async {
      Object? err;
      final client = GeminiClient(
        'k',
        sleep: _noSleep,
        client: MockClient((_) async => _json({}, 403)),
      );
      final s = await GeminiRanker(
        () => client,
        MemoryStore(),
        onFallback: (e) => err = e,
      ).scores('peito', [_ex('Bench_Press', 'chest')]);
      expect(err, isNotNull);
      expect(s['Bench_Press'], 1);
    });
  });

  group('curadoria', () {
    final a = _ex('A', 'chest'), b = _ex('B', 'chest'), c = _ex('C', 'chest');
    final d = _ex('D', 'chest');

    test('aceita só opções válidas e sem repetir na semana', () {
      final days = [
        CurateInput(
          1,
          focusById('chest_triceps'),
          _day(1, [
            [a, b],
            [c, d],
          ]),
        ),
        CurateInput(
          3,
          focusById('chest_triceps'),
          _day(3, [
            [d, b],
          ]),
        ),
      ];
      final res = parseCuration({
        'days': [
          {
            'weekday': 1,
            'picks': [
              {'slot': 0, 'option': 1, 'reason': 'mais estável'},
              {'slot': 1, 'option': 9, 'reason': 'inexistente'},
            ],
          },
          {
            'weekday': 3,
            'picks': [
              // B já foi para a segunda: mantém a regra
              {'slot': 0, 'option': 1, 'reason': 'repetido'},
            ],
          },
          {'weekday': 7, 'picks': []},
        ],
      }, days);
      expect(res[1]!.picks.single.toId, 'B');
      expect(res[3]!.picks, isEmpty);
      expect(res.containsKey(7), isFalse);
    });

    test('aplica a troca mantendo a prescrição', () {
      final g = _day(1, [
        [a, b],
      ]);
      final out = applyCuration(
        g,
        const CuratedDay([CuratedPick('A', 'B', 'protege o ombro')]),
        (id) => id == 'B' ? 20 : null,
      );
      final it = out.workout.items.single;
      expect(it.exerciseId, 'B');
      expect([it.sets, it.reps, it.restSec], [4, 10, 90]);
      expect(it.kg, greaterThan(20));
      expect(out.reasons, {'B': 'protege o ombro'});
    });
  });

  group('alongamentos', () {
    final s1 = _ex('Quad_Stretch', 'quadriceps', mechanic: 'isolation');
    final s2 = _ex('Hamstring_Stretch', 'hamstrings', mechanic: 'isolation');
    final s3 = _ex('Calf_Stretch', 'calves', mechanic: 'isolation');
    GeneratedDay legDay() => GeneratedDay(
      Workout(
        'w',
        'Pernas',
        [PlanItem('Squat', 4, 8)],
        stretches: [PlanItem('Calf_Stretch', 2, 30, restSec: 0)],
      ),
      {'Squat': 'regra', 'Calf_Stretch': 'Alongamento: Panturrilha'},
      const [],
      {
        'quadriceps': [s1],
        'hamstrings': [s2],
        'calves': [s3],
      },
    );

    test('o prompt leva só os alongamentos daquele dia', () {
      final prompt = GeminiCurator(GeminiClient('k')).buildPrompt(
        const TrainingProfile(minutes: 30),
        [CurateInput(2, focusById('legs'), legDay())],
      );
      expect(prompt, contains('alongamentos (escolha 3)'));
      expect(prompt, contains('Quad Stretch | alonga'));
      expect(prompt, isNot(contains('peito')));
    });

    test('a escolha do Gemini substitui a das regras, na ordem dada', () {
      final day = legDay();
      final input = [CurateInput(2, focusById('legs'), day)];
      final res = parseCuration({
        'days': [
          {
            'weekday': 2,
            'picks': [],
            'stretches': [
              {'option': 1, 'reason': 'posterior trabalhou no stiff'},
              {'option': 0, 'reason': 'quadríceps do agachamento'},
              {'option': 1, 'reason': 'repetido: ignorado'},
            ],
          },
        ],
      }, input);
      final out = applyCuration(day, res[2], (_) => null);
      expect(out.workout.stretches.map((i) => i.exerciseId), [
        'Hamstring_Stretch',
        'Quad_Stretch',
      ]);
      expect(out.reasons.containsKey('Calf_Stretch'), isFalse);
      expect(out.reasons['Quad_Stretch'], 'quadríceps do agachamento');
    });

    test('resposta inválida mantém os alongamentos das regras', () {
      final day = legDay();
      final res = parseCuration(
        {
          'days': [
            {
              'weekday': 2,
              'picks': [],
              'stretches': [
                {'option': 99, 'reason': 'não existe'},
                {'option': 0, 'reason': 'só um válido'},
              ],
            },
          ],
        },
        [CurateInput(2, focusById('legs'), day)],
      );
      expect(res[2]!.stretches, isNull);
      final out = applyCuration(day, res[2], (_) => null);
      expect(out.workout.stretches.single.exerciseId, 'Calf_Stretch');
    });

    test('regras: só alonga músculo que o treino do dia trabalhou', () async {
      SharedPreferences.setMockInitialValues({});
      final deps = await AppDependencies.create();
      deps.equipment.setAll({for (final i in equipItems) i.id});
      deps.equipment.save();
      deps.planner.setDays({1, 2, 3, 4, 5});
      await deps.planner.generateWeek();
      // trapézio e lombar alongam pescoço/ombros e lombar (ver stretch_planner)
      const extra = {
        'traps': ['neck', 'shoulders'],
      };
      for (final d in deps.planner.state.drafts.values) {
        if (d.workout.focus.isCardio) continue;
        final trained = <String>{
          for (final i in d.workout.items)
            for (final m in [
              ...deps.catalog.byId(i.exerciseId)!.primary,
              ...deps.catalog.byId(i.exerciseId)!.secondary,
            ])
              ...extra[m] ?? [m],
        };
        expect(d.workout.stretches, isNotEmpty);
        for (final s in d.workout.stretches) {
          final e = deps.catalog.byId(s.exerciseId)!;
          expect(
            e.primary.any(trained.contains),
            isTrue,
            reason:
                '${d.workout.name}: ${e.name} ${e.primary} fora de $trained',
          );
        }
      }
    });
  });

  test('chave do Gemini fica fora do backup', () {
    expect(backupKeys, isNot(contains(geminiKeyKey)));
    expect(backupKeys, isNot(contains(geminiEmbeddingsKey)));
  });

  test('com a chave salva, o planejador usa o Gemini para escolher', () async {
    SharedPreferences.setMockInitialValues({});
    String? prompt;
    final fake = MockClient((r) async {
      if (r.method == 'GET') return _json({'models': []}); // teste da chave
      final body = jsonDecode(r.body) as Map;
      prompt = body['contents'][0]['parts'][0]['text'] as String;
      // escolhe a opção 1 da 1ª vaga de cada dia
      final days = RegExp(r'DIA weekday=(\d)').allMatches(prompt!);
      return _answer({
        'days': [
          for (final m in days)
            {
              'weekday': int.parse(m.group(1)!),
              'picks': [
                {'slot': 0, 'option': 1, 'reason': 'Escolha do Gemini'},
              ],
            },
        ],
      });
    });
    final deps = await AppDependencies.create(geminiHttp: fake);
    deps.equipment.setAll({for (final i in equipItems) i.id});
    deps.equipment.save();
    deps.planner.setDays({1, 3});
    await deps.gemini.saveKey('AIza-teste');
    expect(deps.gemini.state.active, isTrue);

    await deps.planner.generateWeek();
    expect(prompt, contains('vaga 0'));
    expect(deps.planner.state.status, 'Plano montado com o Gemini');
    for (final d in deps.planner.state.drafts.values) {
      expect(d.reasons.values, contains('Escolha do Gemini'));
      expect(d.workout.source, WorkoutSource.gemini);
    }

    // a origem fica salva no treino e volta ao reabrir o app
    deps.planner.commit(replaceDays: true);
    deps.workouts.load();
    expect(deps.workouts.state.workouts.map((w) => w.source).toSet(), {
      WorkoutSource.gemini,
    });
  });

  group('origem do treino', () {
    Future<AppDependencies> gym(http.Client? client) async {
      SharedPreferences.setMockInitialValues({});
      final deps = await AppDependencies.create(geminiHttp: client);
      deps.equipment.setAll({for (final i in equipItems) i.id});
      deps.equipment.save();
      deps.planner.setDays({1, 3});
      return deps;
    }

    test('sem Gemini: "Regras do app"', () async {
      final deps = await gym(null);
      await deps.planner.generateWeek();
      expect(
        deps.planner.state.drafts.values.map((d) => d.workout.source).toSet(),
        {WorkoutSource.rules},
      );
    });

    test('Gemini falhou: fica "Regras do app" e avisa', () async {
      final deps = await gym(
        MockClient((r) async {
          if (r.method == 'GET') return _json({'models': []});
          return _quota(daily: true);
        }),
      );
      await deps.gemini.saveKey('AIza-teste');
      await deps.planner.generateWeek();
      expect(
        deps.planner.state.drafts.values.map((d) => d.workout.source).toSet(),
        {WorkoutSource.rules},
      );
      expect(deps.planner.state.status, contains('Limite grátis'));
    });

    test('treino antigo ou manual não tem origem', () {
      final w = Workout.fromJson({'id': 'x', 'name': 'n', 'items': []});
      expect(w.source, isNull);
      expect(w.toJson().containsKey('src'), isFalse);
      final g = Workout('y', 'n', [], source: WorkoutSource.gemini);
      expect(Workout.fromJson(g.toJson()).source, WorkoutSource.gemini);
    });
  });
}

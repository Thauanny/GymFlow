import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/ai/gemini/gemini_client.dart';
import 'package:gymflow/ai/gemini_curator.dart';
import 'package:gymflow/core/theme/app_theme.dart';
import 'package:gymflow/data/backup/data_reset.dart';
import 'package:gymflow/data/equipment/equipment_catalog.dart';
import 'package:gymflow/domain/training/feedback_insight.dart';
import 'package:gymflow/domain/training/training_profile.dart';
import 'package:gymflow/models/plan_item.dart';
import 'package:gymflow/models/workout.dart';
import 'package:gymflow/models/workout_feedback.dart';
import 'package:gymflow/state/app_dependencies.dart';
import 'package:gymflow/ui/features/progress/feedback_history.dart';
import 'package:gymflow/ui/features/workouts/workout_feedback_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

WorkoutFeedback fb(
  WorkoutEffort effort, {
  String id = 'f',
  int daysAgo = 0,
  String notes = '',
  String name = 'Peito e tríceps',
}) => WorkoutFeedback(
  id: id,
  date: DateTime.now().subtract(Duration(days: daysAgo)),
  effort: effort,
  workoutName: name,
  notes: notes,
);

Workout chest() =>
    Workout('w1', 'Treino', [PlanItem('Bench', 4, 10)], day: 'chest_triceps');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppDependencies> deps() async {
    SharedPreferences.setMockInitialValues({});
    return AppDependencies.create();
  }

  group('tendência das avaliações', () {
    test('uma avaliação só não muda o plano', () {
      expect(feedbackTrend([fb(WorkoutEffort.intense)]), FeedbackTrend.unknown);
      expect(feedbackTrend([]), FeedbackTrend.unknown);
    });

    test('dois treinos intensos seguidos pedem para segurar', () {
      final t = feedbackTrend([
        fb(WorkoutEffort.intense, id: 'a'),
        fb(WorkoutEffort.intense, id: 'b', daysAgo: 2),
      ]);
      expect(t, FeedbackTrend.tooHard);
    });

    test('treinos leves pedem para apertar', () {
      final t = feedbackTrend([
        fb(WorkoutEffort.light, id: 'a'),
        fb(WorkoutEffort.light, id: 'b', daysAgo: 2),
        fb(WorkoutEffort.moderate, id: 'c', daysAgo: 4),
      ]);
      expect(t, FeedbackTrend.tooEasy);
    });

    test('mistura de intenso e leve fica equilibrada', () {
      final t = feedbackTrend([
        fb(WorkoutEffort.intense, id: 'a'),
        fb(WorkoutEffort.light, id: 'b', daysAgo: 2),
      ]);
      expect(t, FeedbackTrend.balanced);
    });

    test('só as últimas avaliações contam', () {
      final t = feedbackTrend([
        for (var i = 0; i < 4; i++)
          fb(WorkoutEffort.light, id: 'novo$i', daysAgo: i),
        for (var i = 0; i < 6; i++)
          fb(WorkoutEffort.intense, id: 'velho$i', daysAgo: 10 + i),
      ]);
      expect(t, FeedbackTrend.tooEasy);
    });
  });

  group('resumo para a IA', () {
    test('leva o comentário do aluno e a tendência', () {
      final brief = feedbackBrief([
        fb(WorkoutEffort.intense, id: 'a', notes: 'o ombro doeu no supino'),
        fb(WorkoutEffort.intense, id: 'b', daysAgo: 2),
      ]);
      expect(brief, contains('Peito e tríceps: intenso'));
      expect(brief, contains('o ombro doeu no supino'));
      expect(brief, contains(FeedbackTrend.tooHard.note));
    });

    test('sem avaliação, nada entra no prompt', () {
      expect(feedbackBrief([]), isEmpty);
    });

    test('o comentário não quebra o prompt (aspas e quebras de linha)', () {
      final brief = feedbackBrief([
        fb(WorkoutEffort.light, id: 'a', notes: 'achei "fácil"\ndemais'),
        fb(WorkoutEffort.light, id: 'b', daysAgo: 1),
      ]);
      expect(brief, contains("'fácil' demais"));
      expect(brief.split('\n').where((l) => l.startsWith('- ')), hasLength(3));
    });

    test('o prompt do curador recebe o resumo', () {
      final prompt = GeminiCurator(GeminiClient('k')).buildPrompt(
        const TrainingProfile(),
        const [],
        feedback: feedbackBrief([
          fb(WorkoutEffort.intense, id: 'a', notes: 'joelho reclamou'),
          fb(WorkoutEffort.intense, id: 'b', daysAgo: 2),
        ]),
      );
      expect(prompt, contains('joelho reclamou'));
      expect(prompt, contains('COMO O ALUNO AVALIOU'));
    });

    test('sem avaliações o prompt fica como era', () {
      final prompt = GeminiCurator(
        GeminiClient('k'),
      ).buildPrompt(const TrainingProfile(), const []);
      expect(prompt, isNot(contains('COMO O ALUNO AVALIOU')));
    });
  });

  group('FeedbackCubit', () {
    test('guarda, ordena da mais recente e sobrevive ao recarregar', () async {
      final d = await deps();
      d.feedback.add(chest(), WorkoutEffort.intense, notes: ' ombro doeu  ');
      final saved = d.feedback.state.items.single;
      expect(saved.effort, WorkoutEffort.intense);
      expect(saved.notes, 'ombro doeu'); // sem espaços nas pontas
      expect(saved.workoutName, 'Peito e tríceps'); // foco do dia

      d.feedback.load();
      expect(d.feedback.state.items.single.notes, 'ombro doeu');
    });

    test('avaliar de novo o mesmo treino no dia troca a anterior', () async {
      final d = await deps();
      final w = chest();
      d.feedback.add(w, WorkoutEffort.light);
      d.feedback.add(w, WorkoutEffort.intense, notes: 'na verdade foi puxado');
      expect(d.feedback.state.items, hasLength(1));
      expect(d.feedback.state.items.single.effort, WorkoutEffort.intense);
      expect(d.feedback.state.forWorkout('w1')?.notes, 'na verdade foi puxado');
    });

    test('apagar tira a avaliação da conta do próximo plano', () async {
      final d = await deps();
      d.feedback.add(chest(), WorkoutEffort.intense);
      final id = d.feedback.state.items.single.id;
      d.feedback.delete(id);
      expect(d.feedback.state.items, isEmpty);
      expect(d.feedback.state.trend, FeedbackTrend.unknown);
    });

    test('apagar o progresso apaga as avaliações', () async {
      final d = await deps();
      d.feedback.add(chest(), WorkoutEffort.moderate);
      await d.dataReset.reset(ResetScope.progress);
      expect(d.feedback.state.items, isEmpty);
    });
  });

  group('evolução do plano', () {
    /// App com academia completa e uma semana (seg, qua) salva.
    Future<AppDependencies> withPlan() async {
      final d = await deps();
      d.equipment.setAll({for (final i in equipItems) i.id});
      d.equipment.save();
      d.planner.setDays({1, 3});
      await d.planner.generateWeek();
      d.planner.commit(replaceDays: true);
      return d;
    }

    test('treinos intensos seguram o tempo e o nível', () async {
      final d = await withPlan();
      final before = d.planner.state.profile;
      for (final w in d.workouts.state.workouts) {
        d.feedback.add(w, WorkoutEffort.intense);
      }
      final change = (await d.planActions.evolvePlan())!;

      expect(d.planner.state.profile.minutes, before.minutes);
      expect(d.planner.state.profile.level, before.level);
      expect(change.summary, contains('ritmo mantido'));
    });

    test('sem avaliação, a evolução sobe o tempo como antes', () async {
      final d = await withPlan();
      final before = d.planner.state.profile.minutes;
      await d.planActions.evolvePlan();
      expect(d.planner.state.profile.minutes, greaterThan(before));
    });
  });

  group('formulário de avaliação', () {
    /// Numa prova de widget o relógio é falso: carregar os assets precisa de
    /// tempo real (`runAsync`), senão a criação nunca termina. A janela fica
    /// com altura de celular para a folha caber inteira e os toques valerem.
    Future<AppDependencies> uiDeps(WidgetTester t) async {
      t.view.physicalSize = const Size(420, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({});
      return (await t.runAsync(AppDependencies.create))!;
    }

    testWidgets('escolher o esforço e comentar salva a avaliação', (t) async {
      final d = await uiDeps(t);
      await t.pumpWidget(
        d.provide(
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: TextButton(
                  onPressed: () => showWorkoutFeedbackSheet(ctx, chest()),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();

      // sem escolher o esforço não dá para salvar
      final save = find.widgetWithText(FilledButton, 'Salvar avaliação');
      expect(t.widget<FilledButton>(save).onPressed, isNull);

      await t.tap(find.text('Intenso'));
      await t.pump();
      await t.enterText(find.byType(TextField), 'o ombro doeu no supino');
      await t.tap(save);
      await t.pumpAndSettle();

      final saved = d.feedback.state.items.single;
      expect(saved.effort, WorkoutEffort.intense);
      expect(saved.notes, 'o ombro doeu no supino');
    });

    testWidgets('"Agora não" fecha sem salvar nada', (t) async {
      final d = await uiDeps(t);
      await t.pumpWidget(
        d.provide(
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: TextButton(
                  onPressed: () => showWorkoutFeedbackSheet(ctx, chest()),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Leve'));
      await t.pump();
      await t.tap(find.widgetWithText(TextButton, 'Agora não'));
      await t.pumpAndSettle();
      // a folha fechou mesmo (senão o teste passaria sem ter tocado em nada)
      expect(find.text('Como foi o treino?'), findsNothing);
      expect(d.feedback.state.items, isEmpty);
    });

    testWidgets('o progresso lista a avaliação e o que ela muda', (t) async {
      final d = await uiDeps(t);
      d.feedback.add(chest(), WorkoutEffort.intense, notes: 'ombro doeu');
      await t.pumpWidget(
        d.provide(
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(
              body: SingleChildScrollView(child: FeedbackHistory()),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('"ombro doeu"'), findsOneWidget);
      expect(find.text('Intenso'), findsOneWidget);
      expect(find.text('Peito e tríceps'), findsOneWidget);
      // uma avaliação só ainda não muda o plano: sem aviso de tendência
      expect(find.textContaining('segurar o volume'), findsNothing);

      d.feedback.add(
        Workout('w2', 'Treino', [PlanItem('Row', 4, 10)], day: 'back_biceps'),
        WorkoutEffort.intense,
      );
      await t.pumpAndSettle();
      expect(find.textContaining('segurar o volume'), findsOneWidget);
    });
  });
}

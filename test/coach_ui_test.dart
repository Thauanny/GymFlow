import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/core/theme/app_theme.dart';
import 'package:gymflow/models/plan_item.dart';
import 'package:gymflow/models/workout.dart';
import 'package:gymflow/state/app_dependencies.dart';
import 'package:gymflow/ui/features/coach/coach_banner.dart';
import 'package:gymflow/ui/features/coach/coach_page.dart';
import 'package:gymflow/ui/shell/app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final size in const [Size(320, 700), Size(1280, 900)]) {
    testWidgets('modo personal sem overflow em ${size.width.toInt()}px', (
      t,
    ) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({});
      final d = (await t.runAsync(AppDependencies.create))!;
      d.workouts.save(Workout('mine', 'Meu treino', [PlanItem('x', 3, 10)]));
      final s = d.coach.addStudent('Maria Eduarda dos Santos Oliveira');

      await t.pumpWidget(
        d.provide(
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: const AppShell(),
          ),
        ),
      );
      await t.pump();
      expect(
        find.textContaining('Treino de', findRichText: true),
        findsNothing,
      );

      // abre a aluna: a faixa aparece e os treinos são os dela (vazios)
      d.coach.open(s.id);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(CoachBanner), findsOneWidget);
      expect(
        find.textContaining('Maria Eduarda', findRichText: true),
        findsWidgets,
      );
      expect(d.workouts.state.workouts, isEmpty);

      // página do personal, nas duas visões
      final ctx = t.element(find.byType(AppShell));
      openCoach(ctx, asCoach: true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Sou personal'), findsOneWidget);
      expect(find.text('Abrir treino'), findsNothing); // sem treino ainda
      expect(find.text('Montar treino'), findsOneWidget);
      await t.tap(find.text('Sou aluno'));
      await t.pump();
      expect(find.text('Abrir arquivo do personal'), findsOneWidget);

      // voltar para os próprios treinos
      d.coach.open(null);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(d.workouts.state.workouts.single.id, 'mine');
    });
  }
}

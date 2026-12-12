import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import 'support/synthetic.dart';

void main() {
  final session = pushUpProfile.createAnalyzer().analyzeAll(
    pushUpFrames(angleCurve(reps: 2, top: 172, bottom: 70), sagPx: 45),
  );

  test('todo perfil do catálogo tem skill', () {
    for (final id in MovementCatalog.standard.profiles.keys) {
      expect(movementSkills, contains(id));
    }
  });

  test('skill usa os critérios numéricos do próprio perfil', () {
    final text = movementSkills['push_up']!.render(pushUpProfile);
    expect(text, contains('elbow em "turn" ≤ 90'));
    expect(text, contains('[verificação: hips]'));
  });

  test('pedido é JSON válido, curto e traz a falha do quadril', () {
    final req = CoachRequest.forSession(session, studentNotes: 'iniciante')!;
    final digest =
        jsonDecode(
              req.user
                  .split('\n')
                  .firstWhere((l) => l.startsWith('{"exercicio"')),
            )
            as Map<String, dynamic>;
    expect(digest['por_rep'], hasLength(2));
    final checks = (digest['por_rep'] as List).first['verificacoes'] as List;
    expect(checks.firstWhere((c) => c['id'] == 'hips')['ok'], isFalse);
    // ~4 caracteres por token: bem abaixo dos limites do plano grátis
    expect((req.system.length + req.user.length) / 4, lessThan(3000));
  });

  test('resposta do LLM é validada', () {
    final fb = CoachFeedback.tryParse({
      'veredito': 'ajustar',
      'resumo': 'Boa amplitude, mas o quadril cai.',
      'prioridades': [
        {
          'problema': 'Quadril caído',
          'reps': [1, 2],
          'dica': 'Contraia o abdômen.',
        },
        {'problema': 'sem dica'},
      ],
    })!;
    expect(fb.verdict, CoachVerdict.adjust);
    expect(fb.priorities, hasLength(1));
    expect(fb.priorities.single.reps, [1, 2]);
    expect(CoachFeedback.tryParse({'veredito': 'talvez'}), isNull);
  });
}

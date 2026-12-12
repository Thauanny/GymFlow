import 'dart:convert';

import '../analysis/analyzers/motion_analyzer.dart';
import '../analysis/form_check.dart';
import '../analysis/rep_report.dart';
import 'movement_skill.dart';
import 'skills.dart';

double _r(double v, [int digits = 1]) =>
    v.isNaN ? double.nan : double.parse(v.toStringAsFixed(digits));

/// Resumo compacto da sessão em números (sem imagens): é o que vai para o
/// LLM. Pequeno o bastante para o plano grátis do Gemini Flash-Lite.
Map<String, Object?> sessionDigest(SessionReport s) {
  Map<String, double> pick(Map<String, double> m) => {
    for (final e in m.entries)
      if (!e.value.isNaN) e.key: _r(e.value),
  };

  Map<String, Object?> check(CheckResult c) => {
    'id': c.id,
    'ok': c.passed,
    'medido': _r(c.measured),
  };

  Map<String, Object?> rep(RepReport r) => {
    'rep': r.index,
    'score': r.score,
    'ida_s': _r(r.rep.awaySeconds, 2),
    'volta_s': _r(r.rep.backSeconds, 2),
    'pico_vel_ms': _r(r.peakConcentricSpeed, 2),
    'inicio': pick(r.rep.first.metrics),
    'virada': pick(r.rep.turn.metrics),
    'fim': pick(r.rep.last.metrics),
    'verificacoes': [
      for (final c in r.results)
        if (!c.skipped) check(c),
    ],
  };

  return {
    'exercicio': s.profile.id,
    'nota': s.score,
    'dados': pick(s.stats),
    if (s.reps.isNotEmpty) 'por_rep': [for (final r in s.reps) rep(r)],
    if (s.results.isNotEmpty)
      'verificacoes_sessao': [
        for (final c in s.results)
          if (!c.skipped) check(c),
      ],
  };
}

/// Pedido pronto para qualquer LLM que responda JSON.
class CoachRequest {
  final String system, user;
  final Map<String, dynamic> schema;
  const CoachRequest(this.system, this.user, this.schema);

  /// null quando o exercício ainda não tem skill.
  static CoachRequest? forSession(
    SessionReport s, {
    String? studentNotes,
    Map<String, MovementSkill> skills = movementSkills,
  }) {
    final skill = skills[s.profile.id];
    if (skill == null || s.isEmpty) return null;
    final user = StringBuffer()
      ..writeln(skill.render(s.profile))
      ..writeln('# Dados da série (medidos por visão computacional)')
      ..writeln(jsonEncode(sessionDigest(s)));
    if (studentNotes != null && studentNotes.trim().isNotEmpty) {
      user.writeln('\n# Observações do aluno\n${studentNotes.trim()}');
    }
    return CoachRequest(coachSystemPrompt, user.toString(), coachSchema);
  }
}

const coachSystemPrompt = '''
Você é um personal trainer experiente analisando uma série filmada.
Você NÃO vê o vídeo: recebe a skill do exercício (critérios de execução
correta) e os números medidos em cada repetição.
Regras:
- Baseie-se SOMENTE nos números e nos critérios da skill. Não invente medidas.
- As verificações automáticas já dizem o que passou; seu papel é interpretar:
  priorizar o que corrigir primeiro, notar padrões entre reps (fadiga,
  profundidade caindo, ritmo mudando) e explicar de forma simples.
- No máximo 3 prioridades, da mais importante para a menos.
- Elogie o que está bom, de forma breve.
- Não faça diagnóstico médico; se houver risco, recomende procurar um profissional.
- Responda em português do Brasil, frases curtas, tom encorajador.
''';

const coachSchema = <String, dynamic>{
  'type': 'OBJECT',
  'properties': {
    'veredito': {
      'type': 'STRING',
      'enum': ['correto', 'ajustar', 'incorreto'],
    },
    'resumo': {'type': 'STRING'},
    'prioridades': {
      'type': 'ARRAY',
      'items': {
        'type': 'OBJECT',
        'properties': {
          'problema': {'type': 'STRING'},
          'reps': {
            'type': 'ARRAY',
            'items': {'type': 'INTEGER'},
          },
          'dica': {'type': 'STRING'},
        },
        'required': ['problema', 'dica'],
      },
    },
    'pontos_positivos': {
      'type': 'ARRAY',
      'items': {'type': 'STRING'},
    },
    'proxima_serie': {'type': 'STRING'},
  },
  'required': ['veredito', 'resumo', 'prioridades'],
};

enum CoachVerdict { correct, adjust, incorrect }

class CoachPriority {
  final String issue, cue;
  final List<int> reps;
  const CoachPriority(this.issue, this.cue, this.reps);
}

/// Resposta do LLM, já validada.
class CoachFeedback {
  final CoachVerdict verdict;
  final String summary;
  final List<CoachPriority> priorities;
  final List<String> positives;
  final String? nextSet;

  const CoachFeedback({
    required this.verdict,
    required this.summary,
    required this.priorities,
    this.positives = const [],
    this.nextSet,
  });

  static CoachFeedback? tryParse(Object? json) {
    if (json is! Map) return null;
    final v = switch (json['veredito']) {
      'correto' => CoachVerdict.correct,
      'ajustar' => CoachVerdict.adjust,
      'incorreto' => CoachVerdict.incorrect,
      _ => null,
    };
    final summary = json['resumo'];
    if (v == null || summary is! String) return null;
    return CoachFeedback(
      verdict: v,
      summary: summary,
      priorities: [
        for (final p in (json['prioridades'] as List? ?? const []))
          if (p is Map && p['problema'] is String && p['dica'] is String)
            CoachPriority(p['problema'] as String, p['dica'] as String, [
              for (final r in (p['reps'] as List? ?? const []))
                if (r is num) r.toInt(),
            ]),
      ],
      positives: [
        for (final s in (json['pontos_positivos'] as List? ?? const []))
          if (s is String) s,
      ],
      nextSet: json['proxima_serie'] as String?,
    );
  }
}

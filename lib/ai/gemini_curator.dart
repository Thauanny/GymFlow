import '../domain/training/day_template.dart';
import '../domain/training/progression.dart';
import '../domain/training/stretch_planner.dart';
import '../domain/training/training_profile.dart';
import '../domain/training/workout_generator.dart';
import '../models/day_focus.dart';
import '../models/exercise.dart';
import '../models/labels.dart';
import '../models/plan_item.dart';
import 'gemini/gemini_client.dart';

/// Troca sugerida pela IA numa vaga.
class CuratedPick {
  final String fromId, toId, reason;
  const CuratedPick(this.fromId, this.toId, this.reason);
}

/// Alongamento escolhido pela IA.
class CuratedStretch {
  final String id, reason;
  const CuratedStretch(this.id, this.reason);
}

/// Revisão de um dia: trocas por vaga e, se veio válida, a nova lista de
/// alongamentos (nula = mantém a das regras).
class CuratedDay {
  final List<CuratedPick> picks;
  final List<CuratedStretch>? stretches;
  const CuratedDay(this.picks, [this.stretches]);
}

extension on GeneratedDay {
  /// Candidatos de alongamento em lista única (o índice é a "opção").
  List<(String, Exercise)> get stretchList => [
    for (final e in stretchOptions.entries)
      for (final x in e.value) (e.key, x),
  ];

  bool get hasWork => choices.isNotEmpty || stretchOptions.isNotEmpty;
}

/// Dia gerado pelas regras, a ser revisado.
class CurateInput {
  final int weekday;
  final DayFocus focus;
  final GeneratedDay day;
  const CurateInput(this.weekday, this.focus, this.day);
}

const _system = '''
Você é um personal trainer experiente montando a ficha de musculação de um aluno.
Um algoritmo já escolheu, para cada vaga do treino, uma lista curta de exercícios
possíveis com o equipamento do aluno (opção 0 = escolha atual do algoritmo).
Para CADA vaga, escolha a melhor opção considerando:
- objetivo, nível e texto livre do aluno (incluindo dores, lesões e preferências:
  evite opções que agravem a queixa citada);
- vaga "compound" pede multiarticular; "isolation" pede monoarticular;
- variedade de ângulos, pegadas e equipamentos no mesmo dia; não repita
  o mesmo movimento em dias diferentes da semana;
- iniciantes: prefira máquinas e movimentos estáveis; avançados: livres e compostos pesados;
- como o aluno avaliou os últimos treinos (quando vier no texto): leve a sério o
  que ele escreveu. Achou pesado demais, ou citou dor/cansaço num movimento?
  Escolha opções mais estáveis e menos exigentes para aquele músculo. Achou fácil
  demais? Prefira as opções mais desafiadoras entre as válidas.
Mantenha a opção 0 quando ela já for adequada.
ALONGAMENTOS (quando o dia tiver a lista): escolha a quantidade pedida, na
ordem de execução (em pé → sentado → deitado), para os músculos MAIS
trabalhados no treino final do dia (já com as suas trocas), sem dois na mesma
posição e respeitando dores/lesões. Não alongue músculo que não foi treinado.
Responda SÓ em JSON. "reason": frase curta em português (máx. 90 caracteres)
dizendo por que o exercício serve ao aluno.
''';

final _schema = <String, dynamic>{
  'type': 'OBJECT',
  'properties': {
    'days': {
      'type': 'ARRAY',
      'items': {
        'type': 'OBJECT',
        'properties': {
          'weekday': {'type': 'INTEGER'},
          'stretches': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'option': {'type': 'INTEGER'},
                'reason': {'type': 'STRING'},
              },
              'required': ['option', 'reason'],
            },
          },
          'picks': {
            'type': 'ARRAY',
            'items': {
              'type': 'OBJECT',
              'properties': {
                'slot': {'type': 'INTEGER'},
                'option': {'type': 'INTEGER'},
                'reason': {'type': 'STRING'},
              },
              'required': ['slot', 'option', 'reason'],
            },
          },
        },
        'required': ['weekday', 'picks'],
      },
    },
  },
  'required': ['days'],
};

/// Pede ao Gemini para escolher, entre as alternativas de cada vaga, o melhor
/// exercício para o aluno. As regras continuam definindo vagas, séries e
/// repetições; a IA só escolhe DENTRO das opções válidas, então uma resposta
/// estranha nunca gera um treino quebrado. Uma única chamada para a semana.
class GeminiCurator {
  final GeminiClient client;
  const GeminiCurator(this.client);

  /// [feedback]: avaliações recentes dos treinos (ver `feedbackBrief`); vazio
  /// quando o aluno ainda não avaliou nenhum.
  String buildPrompt(
    TrainingProfile profile,
    List<CurateInput> days, {
    String feedback = '',
  }) {
    final b = StringBuffer()
      ..writeln('ALUNO')
      ..writeln(
        '- objetivo: ${profile.goal.label} (${profile.goal.description})',
      )
      ..writeln('- nível: ${levelNames[profile.level] ?? profile.level}')
      ..writeln('- tempo por treino: ${profile.minutes} min');
    if (profile.goalText.trim().isNotEmpty) {
      b.writeln('- o aluno escreveu: "${profile.goalText.trim()}"');
    }
    b.writeln();
    if (feedback.trim().isNotEmpty) {
      b
        ..writeln(feedback.trim())
        ..writeln();
    }
    for (final d in days) {
      if (!d.day.hasWork) continue;
      b.writeln(
        'DIA weekday=${d.weekday} (${weekdayFull[d.weekday - 1]}) — ${d.focus.label}',
      );
      for (var i = 0; i < d.day.choices.length; i++) {
        final c = d.day.choices[i];
        b.writeln(
          '  vaga $i: ${muscleLabel(c.slot.muscle)} '
          '(${c.slot.role == SlotRole.compound ? 'compound' : 'isolation'})',
        );
        for (var j = 0; j < c.options.length; j++) {
          final e = c.options[j];
          b.writeln(
            '    $j) ${e.name} | ${e.equipKey} | ${e.level} | '
            '${e.mechanic ?? '-'} | ${e.primary.join('/')}',
          );
        }
      }
      final st = d.day.stretchList;
      if (st.isNotEmpty) {
        final n = stretchCountFor(profile.minutes).clamp(1, st.length);
        b.writeln('  alongamentos (escolha $n):');
        for (var j = 0; j < st.length; j++) {
          b.writeln(
            '    $j) ${st[j].$2.name} | alonga ${muscleLabel(st[j].$1)}',
          );
        }
      }
      b.writeln();
    }
    return b.toString();
  }

  /// Trocas por dia (chave = weekday). Lança erro do Gemini se falhar.
  Future<Map<int, CuratedDay>> curate(
    TrainingProfile profile,
    List<CurateInput> days, {
    String feedback = '',
  }) async {
    final withSlots = days.where((d) => d.day.hasWork).toList();
    if (withSlots.isEmpty) return {};
    final json = await client.generateJson(
      system: _system,
      user: buildPrompt(profile, withSlots, feedback: feedback),
      schema: _schema,
      temperature: .3,
    );
    return parseCuration(json, withSlots);
  }
}

/// Valida a resposta: só aceita opções que existem, sem repetir exercício no
/// mesmo dia nem na semana. O que for inválido fica com a escolha das regras.
Map<int, CuratedDay> parseCuration(Object? json, List<CurateInput> days) {
  final out = <int, CuratedDay>{};
  if (json is! Map || json['days'] is! List) return out;
  final byDay = {for (final d in days) d.weekday: d};
  // tudo que as regras já puseram na semana
  final used = <String>{
    for (final d in days) ...d.day.choices.map((c) => c.picked.id),
  };
  for (final raw in json['days'] as List) {
    if (raw is! Map) continue;
    final d = byDay[(raw['weekday'] as num?)?.toInt()];
    if (d == null || out.containsKey(d.weekday)) continue;
    final picks = <CuratedPick>[];
    final slotsDone = <int>{};
    for (final p in (raw['picks'] as List?) ?? const []) {
      if (p is! Map) continue;
      final slot = (p['slot'] as num?)?.toInt();
      final opt = (p['option'] as num?)?.toInt();
      if (slot == null || opt == null) continue;
      if (slot < 0 || slot >= d.day.choices.length || !slotsDone.add(slot)) {
        continue;
      }
      final c = d.day.choices[slot];
      if (opt < 0 || opt >= c.options.length) continue;
      final to = c.options[opt];
      final reason = _clip('${p['reason'] ?? ''}', 120);
      if (to.id == c.picked.id) {
        if (reason.isNotEmpty) picks.add(CuratedPick(to.id, to.id, reason));
        continue;
      }
      if (used.contains(to.id)) continue; // já está em outra vaga/dia
      used
        ..remove(c.picked.id)
        ..add(to.id);
      picks.add(CuratedPick(c.picked.id, to.id, reason));
    }
    out[d.weekday] = CuratedDay(picks, _parseStretches(raw['stretches'], d));
  }
  return out;
}

/// Alongamentos válidos (sem repetir, só da lista). Menos de 2 válidos (quando
/// havia opções para isso) = resposta ruim: mantém os das regras.
List<CuratedStretch>? _parseStretches(Object? raw, CurateInput d) {
  final list = d.day.stretchList;
  if (raw is! List || list.isEmpty) return null;
  final out = <CuratedStretch>[];
  final seen = <String>{};
  for (final p in raw) {
    if (p is! Map) continue;
    final i = (p['option'] as num?)?.toInt();
    if (i == null || i < 0 || i >= list.length) continue;
    final e = list[i].$2;
    if (!seen.add(e.id)) continue;
    out.add(CuratedStretch(e.id, _clip('${p['reason'] ?? ''}', 120)));
  }
  return out.length >= (list.length < 2 ? 1 : 2) ? out : null;
}

String _clip(String s, int max) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.length <= max ? t : '${t.substring(0, max - 1)}…';
}

/// Aplica as trocas ao dia: mesma prescrição (séries, repetições, descanso),
/// carga sugerida a partir do histórico do novo exercício e o motivo da IA.
GeneratedDay applyCuration(
  GeneratedDay day,
  CuratedDay? curated,
  double? Function(String exerciseId) lastLoad,
) {
  if (curated == null) return day;
  final items = [...day.workout.items];
  final reasons = {...day.reasons};
  final stretches = curated.stretches;
  if (stretches != null) {
    for (final s in day.workout.stretches) {
      reasons.remove(s.exerciseId);
    }
    day.workout.stretches
      ..clear()
      ..addAll([
        for (final s in stretches)
          PlanItem(s.id, stretchSets, stretchHoldSec, restSec: 0),
      ]);
    for (final s in stretches) {
      if (s.reason.isNotEmpty) reasons[s.id] = s.reason;
    }
  }
  for (final p in curated.picks) {
    final i = items.indexWhere((it) => it.exerciseId == p.fromId);
    if (i < 0) continue;
    if (p.fromId != p.toId) {
      final old = items[i];
      final last = lastLoad(p.toId);
      items[i] = PlanItem(
        p.toId,
        old.sets,
        old.reps,
        restSec: old.restSec,
        kg: last == null ? null : nextLoad(last),
      );
      reasons.remove(p.fromId);
    }
    if (p.reason.isNotEmpty) reasons[p.toId] = p.reason;
  }
  final w = day.workout
    ..items.clear()
    ..items.addAll(items);
  return GeneratedDay(w, reasons, day.choices, day.stretchOptions);
}

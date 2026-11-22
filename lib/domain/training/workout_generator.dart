import '../../models/day_focus.dart';
import '../../models/exercise.dart';
import '../../models/labels.dart';
import '../../models/plan_item.dart';
import '../../models/workout.dart';
import 'day_template.dart';
import 'exercise_filter.dart';
import 'exercise_scorer.dart';
import 'prescription.dart';
import 'progression.dart';
import 'stretch_planner.dart';
import 'stable_hash.dart';
import 'training_profile.dart';

/// Pedido de geração de um dia de treino.
class GenerationRequest {
  final TrainingProfile profile;
  final DayFocus focus;
  final int weekday;
  final List<Exercise>
  pool; // exercícios possíveis com o equipamento do usuário
  final Set<String> emphasis;
  final Set<String> avoidIds; // já usados em outros dias da semana
  final Map<String, double> relevance; // 0..1, vindo do texto do objetivo
  final int seed;
  final double? Function(String exerciseId) lastLoad;
  final bool Function(Exercise) hasGif;

  /// Alongamentos possíveis (usados só se o perfil pedir alongamento).
  final List<Exercise> stretchPool;

  /// GIF do exercício (para não repetir a mesma imagem na ficha).
  final String? Function(Exercise) gifUrl;

  const GenerationRequest({
    required this.profile,
    required this.focus,
    required this.weekday,
    required this.pool,
    required this.hasGif,
    this.emphasis = const {},
    this.avoidIds = const {},
    this.relevance = const {},
    this.seed = 0,
    this.stretchPool = const [],
    this.gifUrl = _noGif,
    this.lastLoad = _noLoad,
  });
}

double? _noLoad(String _) => null;
String? _noGif(Exercise _) => null;

/// Uma vaga preenchida: o escolhido pelas regras e as melhores alternativas
/// (em ordem de nota, o escolhido primeiro). A IA pode trocar dentro delas.
class SlotChoice {
  final Slot slot;
  final List<Exercise> options;
  const SlotChoice(this.slot, this.options);

  Exercise get picked => options.first;
}

/// Treino gerado + o motivo de cada escolha.
class GeneratedDay {
  final Workout workout;
  final Map<String, String> reasons;

  /// Vagas de força com as alternativas (vazio em dias de cardio).
  final List<SlotChoice> choices;

  /// Alongamentos possíveis por músculo treinado (para a IA escolher).
  final Map<String, List<Exercise>> stretchOptions;
  const GeneratedDay(
    this.workout,
    this.reasons, [
    this.choices = const [],
    this.stretchOptions = const {},
  ]);
}

/// Quantas alternativas por vaga ficam disponíveis para a IA.
const slotOptionCount = 6;

/// Gera um dia de treino a partir de regras (modelo do dia, vagas, pontuação).
class WorkoutGenerator {
  GeneratedDay generate(GenerationRequest r) {
    final eligible = r.pool.where((e) => isEligible(e, r.profile)).toList();
    final items = <PlanItem>[];
    final reasons = <String, String>{};
    final choices = <SlotChoice>[];

    if (r.focus.isCardio) {
      _addCardio(r, eligible, items, reasons, _cardioCount(r.profile.minutes));
    } else {
      _addStrength(r, eligible, items, reasons, choices);
      if (r.profile.goal == TrainingGoal.fatLoss) {
        _addCardio(r, eligible, items, reasons, 1, finisher: true);
      }
    }
    final byId = {for (final e in r.pool) e.id: e};
    final trained = [for (final i in items) ?byId[i.exerciseId]];
    final workout = Workout(
      '${DateTime.now().microsecondsSinceEpoch}-${r.weekday}',
      '${r.focus.label} - ${weekdayNames[r.weekday - 1]}',
      items,
      day: r.focus.id,
      weekday: r.weekday,
      source: WorkoutSource.rules,
      stretches: r.profile.stretching
          ? planStretches(r, reasons, trained: trained)
          : <PlanItem>[],
    );
    return GeneratedDay(
      workout,
      reasons,
      choices,
      // só os músculos dos exercícios que entraram no treino deste dia
      stretchCandidates(r, trained),
    );
  }

  int _cardioCount(int minutes) => (minutes ~/ 25).clamp(1, 3);

  void _addStrength(
    GenerationRequest r,
    List<Exercise> eligible,
    List<PlanItem> items,
    Map<String, String> reasons,
    List<SlotChoice> choices,
  ) {
    final pool = eligible.where((e) => !e.isCardio).toList();
    final target = exerciseCountFor(r.profile.minutes);
    final chosen = <Exercise>[];
    final roles = <String, SlotRole>{};

    for (final slot in buildSlots(r.focus, r.emphasis)) {
      if (chosen.length >= target) break;
      final ranked = _rank(r, pool, slot, chosen);
      if (ranked.isEmpty) continue;
      final e = ranked.first;
      choices.add(SlotChoice(slot, ranked.take(slotOptionCount).toList()));
      chosen.add(e);
      roles[e.id] = slot.role;
      reasons[e.id] = _reason(e, slot);
    }
    // Compostos primeiro (mantém a ordem de prioridade dentro de cada grupo).
    chosen.sort((a, b) {
      final ra = roles[a.id] == SlotRole.compound ? 0 : 1;
      final rb = roles[b.id] == SlotRole.compound ? 0 : 1;
      return ra - rb;
    });
    for (final e in chosen) {
      final p = prescribe(r.profile.goal, roles[e.id]!, r.profile.level);
      final last = r.lastLoad(e.id);
      items.add(
        PlanItem(
          e.id,
          p.sets,
          p.reps,
          restSec: p.restSec,
          kg: last == null ? null : nextLoad(last),
        ),
      );
    }
  }

  /// Candidatos da vaga, do melhor ao pior.
  List<Exercise> _rank(
    GenerationRequest r,
    List<Exercise> pool,
    Slot slot,
    List<Exercise> chosen,
  ) {
    final taken = chosen.map((e) => e.id).toSet();
    var candidates = pool
        .where((e) => !taken.contains(e.id) && e.primary.contains(slot.muscle))
        .toList();
    if (candidates.isEmpty) {
      candidates = pool
          .where(
            (e) => !taken.contains(e.id) && e.secondary.contains(slot.muscle),
          )
          .toList();
    }
    if (candidates.isEmpty) return const [];
    final ctx = ScoreContext(
      profile: r.profile,
      slot: slot,
      chosen: chosen,
      avoidIds: r.avoidIds,
      relevance: r.relevance,
      seed: r.seed,
      hasGif: r.hasGif,
    );
    final scores = {for (final e in candidates) e.id: scoreExercise(e, ctx)};
    // estável: em empate, mantém a ordem do catálogo (como antes)
    final order = {
      for (var i = 0; i < candidates.length; i++) candidates[i].id: i,
    };
    return candidates..sort((a, b) {
      final c = scores[b.id]!.compareTo(scores[a.id]!);
      return c != 0 ? c : order[a.id]!.compareTo(order[b.id]!);
    });
  }

  void _addCardio(
    GenerationRequest r,
    List<Exercise> eligible,
    List<PlanItem> items,
    Map<String, String> reasons,
    int count, {
    bool finisher = false,
  }) {
    var pool = eligible.where((e) => e.isCardio).toList();
    if (pool.isEmpty) {
      pool = eligible.where((e) => e.category == 'plyometrics').toList();
    }
    if (pool.isEmpty) return;
    pool.sort((a, b) {
      double s(Exercise e) =>
          (r.hasGif(e) ? 1 : 0) +
          (r.avoidIds.contains(e.id) ? -1 : 0) +
          ((stableHash(e.id) ^ r.seed) % 100) / 100;
      return s(b).compareTo(s(a));
    });
    final minutes = finisher ? 15 : (r.profile.minutes / count).round();
    for (final e in pool.take(count)) {
      items.add(PlanItem(e.id, 1, minutes, restSec: 0));
      reasons[e.id] = finisher
          ? 'Finalizador de cardio para aumentar o gasto calórico'
          : 'Cardio para condicionamento';
    }
  }

  String _reason(Exercise e, Slot slot) {
    final kind = slot.role == SlotRole.compound ? 'Composto' : 'Isolador';
    return '$kind para ${muscleLabel(slot.muscle)}';
  }
}

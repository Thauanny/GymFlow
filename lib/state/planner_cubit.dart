import 'package:flutter_bloc/flutter_bloc.dart';

import '../ai/gemini/gemini_client.dart';
import '../ai/gemini/gemini_errors.dart';
import '../ai/gemini_curator.dart';
import '../ai/gemini_ranker.dart';
import '../ai/goal_text.dart';
import '../ai/relevance_ranker.dart';
import '../data/equipment/equipment_matcher.dart';
import '../data/gif_catalog.dart';
import '../data/storage/key_value_store.dart';
import '../domain/training/day_template.dart';
import '../domain/training/dual_cable.dart';
import '../domain/training/prescription.dart';
import '../domain/training/progression.dart';
import '../domain/training/recovery.dart';
import '../domain/training/split_planner.dart';
import '../domain/training/stretch_planner.dart';
import '../domain/training/substitutes.dart';
import '../domain/training/training_profile.dart';
import '../domain/training/workout_generator.dart';
import '../models/day_focus.dart';
import '../models/exercise.dart';
import '../models/labels.dart';
import '../models/plan_item.dart';
import '../models/workout.dart';
import 'equipment_cubit.dart';
import 'feedback_cubit.dart';
import 'planner_state.dart';
import 'progress_cubit.dart';
import 'workouts_cubit.dart';

const _profileKey = 'profile';
const _settingsKey = 'day_settings';
const _avoidKey = 'avoid_items';

/// Orquestra a geração do plano semanal (perfil, dias, foco e rascunhos).
class PlannerCubit extends Cubit<PlannerState> {
  final KeyValueStore _store;
  final EquipmentCubit _equipment;
  final WorkoutsCubit _workouts;
  final ProgressCubit _progress;
  final GifCatalog _gifs;
  final FeedbackCubit _feedback;
  final WorkoutGenerator _generator;
  final RelevanceRanker _keyword, _semantic;

  /// Cliente do Gemini quando a IA do Google está ligada (nulo = desligada).
  final GeminiClient? Function() _gemini;
  int _round = 0;

  /// Último problema com o Gemini nesta geração (nulo = deu tudo certo).
  String? _aiIssue;

  PlannerCubit(
    this._store,
    this._equipment,
    this._workouts,
    this._progress,
    this._gifs,
    this._feedback,
    this._generator,
    this._keyword,
    this._semantic, {
    GeminiClient? Function()? gemini,
  }) : _gemini = gemini ?? _noGemini,
       super(const PlannerState());

  static GeminiClient? _noGemini() => null;

  /// A IA do Google (Gemini) está ligada nas configurações?
  bool get geminiOn => _gemini() != null;

  GeminiClient? _client;
  late final GeminiRanker _geminiRanker = GeminiRanker(
    () => _client!,
    _store,
    fallback: _keyword,
    onFallback: (e) => _aiIssue = _issue(e),
  );

  static String _issue(Object e) => e is GeminiException
      ? e.message
      : 'Gemini indisponível agora; usei as regras do app.';

  List<int> get days => _workouts.state.sortedDays;

  void load() {
    final settings = <int, DaySetting>{};
    for (final e in _store.readMap(_settingsKey).entries) {
      final m = e.value as Map;
      settings[int.parse(e.key)] = DaySetting(
        focusById(m['f'] as String?).id,
        Set<String>.from(m['e'] ?? []),
      );
    }
    final profile = TrainingProfile.fromJson(_store.readMap(_profileKey));
    // dias sem foco salvo recebem a divisão sugerida
    for (final e in suggestSplit(days, profile).entries) {
      settings.putIfAbsent(e.key, () => DaySetting(e.value));
    }
    emit(
      state.copyWith(
        profile: profile,
        settings: settings,
        drafts: const {},
        avoidedItems: {...?_store.getStringList(_avoidKey)},
      ),
    );
  }

  void _persist(PlannerState next) {
    _store.writeMap(_profileKey, next.profile.toJson());
    _store.writeMap(_settingsKey, {
      for (final e in next.settings.entries)
        '${e.key}': {'f': e.value.focus, 'e': e.value.emphasis.toList()},
    });
    emit(next);
  }

  // ---------------------------------------------------------------- Configuração

  void setDays(Set<int> chosen) {
    _workouts.setTrainDays(chosen);
    _applySplit(
      state.copyWith(
        drafts: {...state.drafts}..removeWhere((d, _) => !chosen.contains(d)),
      ),
      state.profile,
    );
  }

  /// Aplica a divisão sugerida para os dias escolhidos.
  void autoSplit() => _applySplit(state, state.profile);

  void _applySplit(PlannerState base, TrainingProfile profile) {
    final split = suggestSplit(days, profile);
    _persist(
      base.copyWith(
        profile: profile,
        settings: {for (final e in split.entries) e.key: DaySetting(e.value)},
      ),
    );
  }

  void updateProfile(TrainingProfile profile) {
    if (profile.level != state.profile.level) {
      _applySplit(state, profile); // a divisão depende do nível
    } else {
      _persist(state.copyWith(profile: profile));
    }
  }

  /// Marca/desmarca um aparelho que não deve entrar nos treinos gerados.
  void toggleAvoid(String itemId) {
    final next = {...state.avoidedItems};
    next.contains(itemId) ? next.remove(itemId) : next.add(itemId);
    _store.setStringList(_avoidKey, next.toList());
    emit(state.copyWith(avoidedItems: next));
  }

  /// Exercícios possíveis: equipamentos salvos, menos os aparelhos evitados.
  List<Exercise> get pool {
    final noDualCable = state.avoidedItems.contains(dualCableKey);
    return [
      for (final e in _equipment.state.available)
        if (!state.avoidedItems.contains(itemForExercise(e)?.id) &&
            !(noDualCable && usesDualCable(e)))
          e,
    ];
  }

  /// Alongamentos possíveis: os que usam o equipamento escolhido (elásticos,
  /// bola, rolo...) e os sem equipamento.
  List<Exercise> get stretchPool => _equipment.stretches;

  /// Alongamentos para um treino que já existe (ex.: criado antes do recurso).
  /// Segue os músculos dos exercícios desse treino.
  List<PlanItem> stretchesFor(Workout w) {
    final reasons = <String, String>{};
    final byId = {for (final e in _equipment.state.available) e.id: e};
    return planStretches(
      GenerationRequest(
        profile: state.profile,
        focus: w.focus,
        weekday: w.weekday ?? 1,
        pool: const [],
        stretchPool: stretchPool,
        gifUrl: _gifs.gifFor,
        emphasis: state.emphasisFor(w.weekday ?? 0),
        seed: DateTime.now().millisecondsSinceEpoch % 100000,
        hasGif: (e) => _gifs.gifFor(e) != null,
      ),
      reasons,
      trained: [for (final i in w.items) ?byId[i.exerciseId]],
    );
  }

  /// Trocas para um alongamento: mesmo músculo, sem repetir os do plano nem
  /// a mesma imagem.
  List<Exercise> stretchSubstitutesFor(
    Exercise current, {
    Set<String>? exclude,
  }) {
    final used =
        exclude ??
        {
          for (final d in state.drafts.values)
            ...d.workout.stretches.map((i) => i.exerciseId),
        };
    final gifs = {
      for (final id in used)
        _gifs.gifFor(
          stretchPool.firstWhere((e) => e.id == id, orElse: () => current),
        ),
    };
    final out = <Exercise>[];
    final seen = <String?>{};
    final c =
        stretchPool
            .where(
              (e) =>
                  e.id != current.id &&
                  !used.contains(e.id) &&
                  e.mainMuscle == current.mainMuscle,
            )
            .toList()
          ..sort((a, b) {
            int s(Exercise e) =>
                _gifs.gifFor(e) != null ? 2 : (e.images.isNotEmpty ? 1 : 0);
            return s(b) - s(a);
          });
    for (final e in c) {
      final g = _gifs.gifFor(e);
      if (g != null && (gifs.contains(g) || seen.contains(g))) continue;
      seen.add(g);
      out.add(e);
      if (out.length >= 6) break;
    }
    return out;
  }

  void swapStretch(int day, int index, Exercise replacement) {
    final draft = state.drafts[day];
    if (draft == null) return;
    final old = draft.workout.stretches[index];
    draft.workout.stretches[index] = PlanItem(
      replacement.id,
      old.sets,
      old.reps,
      restSec: 0,
    );
    draft.reasons[replacement.id] = 'Troca sugerida do mesmo músculo';
    emit(state.copyWith(drafts: {...state.drafts}));
  }

  void setSemantic(bool value) => emit(state.copyWith(useSemantic: value));

  void setFocus(int d, String focusId) => _persist(
    state.copyWith(settings: {...state.settings, d: DaySetting(focusId)}),
  );

  void toggleEmphasis(int d, String muscle) {
    final current = state.settings[d] ?? const DaySetting('full');
    final emphasis = {...current.emphasis};
    emphasis.contains(muscle) ? emphasis.remove(muscle) : emphasis.add(muscle);
    _persist(
      state.copyWith(
        settings: {...state.settings, d: DaySetting(current.focus, emphasis)},
      ),
    );
  }

  List<String> get warnings =>
      recoveryWarnings({for (final d in days) d: state.focusFor(d)});

  // ------------------------------------------------------------------- Geração

  Future<Map<String, double>> relevance(List<Exercise> pool) async {
    final text = state.profile.goalText.trim();
    if (text.isEmpty) return {};
    _client = _gemini();
    if (_client != null) {
      emit(state.copyWith(status: 'Entendendo seu objetivo com o Gemini...'));
      return _geminiRanker.scores(
        text,
        pool,
        onProgress: (p) => emit(state.copyWith(progress: p)),
      );
    }
    emit(
      state.copyWith(
        status: state.useSemantic
            ? 'Carregando IA no navegador (só na 1ª vez)...'
            : 'Interpretando seu objetivo...',
      ),
    );
    final ranker = state.useSemantic ? _semantic : _keyword;
    return ranker.scores(
      text,
      pool,
      onProgress: (p) => emit(state.copyWith(progress: p)),
    );
  }

  /// Gera o treino de um dia com o perfil atual (usado pelo planejador e por
  /// "Mudar plano"). Dá destaque aos músculos do dia e aos citados no objetivo.
  GeneratedDay buildDay({
    required int day,
    required DayFocus focus,
    required Set<String> avoid,
    required Map<String, double> relevance,
    required int seed,
  }) {
    final textMuscles = musclesFromText(state.profile.goalText);
    return _generator.generate(
      GenerationRequest(
        profile: state.profile,
        focus: focus,
        weekday: day,
        pool: pool,
        emphasis: {
          ...state.emphasisFor(day),
          ...textMuscles.where(focus.muscles.contains),
        },
        avoidIds: avoid,
        relevance: relevance,
        seed: seed,
        lastLoad: _progress.lastLoad,
        stretchPool: stretchPool,
        gifUrl: _gifs.gifFor,
        hasGif: (e) => _gifs.gifFor(e) != null,
      ),
    );
  }

  /// Revisão dos dias gerados pelo Gemini: escolhe, entre as alternativas de
  /// cada vaga, o melhor exercício para o aluno. Sem IA (ou se ela falhar),
  /// devolve os dias como vieram das regras.
  Future<Map<int, GeneratedDay>> curate(List<CurateInput> days) async {
    final original = {for (final d in days) d.weekday: d.day};
    final client = _gemini();
    if (client == null || days.every((d) => d.day.choices.isEmpty)) {
      return original;
    }
    emit(state.copyWith(status: 'Gemini revisando os exercícios...'));
    try {
      // o que o aluno achou dos últimos treinos entra na revisão
      final res = await GeminiCurator(
        client,
      ).curate(state.profile, days, feedback: _feedback.state.brief);
      return {
        for (final d in days)
          d.weekday: applyCuration(d.day, res[d.weekday], _progress.lastLoad)
            // só os dias que o Gemini revisou (cardio não tem o que escolher)
            ..workout.source = res.containsKey(d.weekday)
                ? WorkoutSource.gemini
                : WorkoutSource.rules,
      };
    } catch (e) {
      _aiIssue = _issue(e);
      return original;
    }
  }

  /// Mensagem final da geração (com aviso se o Gemini falhou).
  String doneStatus(Map<String, double> scores) {
    if (geminiOn) {
      return _aiIssue == null ? 'Plano montado com o Gemini' : _aiIssue!;
    }
    return scores.isNotEmpty && state.useSemantic
        ? 'Plano gerado com IA semântica'
        : 'Plano gerado';
  }

  /// Zera o aviso de falha do Gemini antes de uma nova geração.
  void resetAiIssue() => _aiIssue = null;

  Future<void> generateWeek() => _generate(days);
  Future<void> generateDay(int d) => _generate([d]);

  Future<void> _generate(List<int> target) async {
    final pool = this.pool;
    if (state.busy || target.isEmpty) return;
    if (pool.isEmpty) {
      emit(
        state.copyWith(
          status: 'Todos os aparelhos disponíveis estão marcados para evitar.',
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        busy: true,
        progress: 0,
        status: target.length > 1
            ? 'Montando sua semana...'
            : 'Montando o treino do dia...',
      ),
    );
    // A geração é quase instantânea; a pausa deixa o carregamento visível.
    await Future<void>.delayed(const Duration(milliseconds: 900));
    try {
      _aiIssue = null;
      final scores = await relevance(pool);
      final drafts = {...state.drafts};
      final generated = <CurateInput>[];
      _round++;
      for (final d in target) {
        final focus = focusById(state.focusFor(d));
        final g = buildDay(
          day: d,
          focus: focus,
          // evita repetir os outros dias e a versão anterior deste dia
          avoid: {
            for (final o in drafts.values)
              ...o.workout.items.map((i) => i.exerciseId),
          },
          relevance: scores,
          seed: _round * 7919 + d,
        );
        drafts[d] = DayDraft(g.workout, g.reasons);
        generated.add(CurateInput(d, focus, g));
      }
      for (final e in (await curate(generated)).entries) {
        drafts[e.key] = DayDraft(e.value.workout, e.value.reasons);
      }
      emit(state.copyWith(drafts: drafts, status: doneStatus(scores)));
    } finally {
      emit(state.copyWith(busy: false));
    }
  }

  // ------------------------------------------------------------ Edição de rascunho

  List<Exercise> substitutesFor(Exercise current) {
    final used = {
      for (final d in state.drafts.values)
        ...d.workout.items.map((i) => i.exerciseId),
    };
    return suggestSubstitutes(
      current: current,
      pool: pool,
      exclude: used,
      profile: state.profile,
    );
  }

  /// Todas as trocas possíveis para [current], agrupadas (sem corte).
  SubstituteOptions substituteOptionsFor(
    Exercise current, {
    Set<String>? exclude,
  }) {
    final used =
        exclude ??
        {
          for (final d in state.drafts.values)
            ...d.workout.items.map((i) => i.exerciseId),
        };
    return substituteOptions(
      current: current,
      pool: pool,
      exclude: used,
      profile: state.profile,
    );
  }

  void swapExercise(int day, int index, Exercise replacement) {
    final draft = state.drafts[day];
    if (draft == null) return;
    final old = draft.workout.items[index];
    draft.workout.items[index] = PlanItem(
      replacement.id,
      old.sets,
      old.reps,
      restSec: old.restSec,
      kg: _progress.lastLoad(replacement.id),
    );
    draft.reasons[replacement.id] = 'Troca sugerida do mesmo músculo';
    emit(state.copyWith(drafts: {...state.drafts}));
  }

  /// Acrescenta um exercício escolhido pelo usuário ao dia gerado.
  void addExercise(int day, Exercise e) {
    final draft = state.drafts[day];
    if (draft == null || draft.workout.items.any((i) => i.exerciseId == e.id)) {
      return;
    }
    final last = _progress.lastLoad(e.id);
    final p = prescribe(
      state.profile.goal,
      e.isCompound ? SlotRole.compound : SlotRole.isolation,
      state.profile.level,
    );
    draft.workout.items.add(
      e.isCardio
          ? PlanItem(e.id, 1, 20, restSec: 0)
          : PlanItem(
              e.id,
              p.sets,
              p.reps,
              restSec: p.restSec,
              kg: last == null ? null : nextLoad(last),
            ),
    );
    draft.reasons[e.id] = 'Adicionado por você';
    emit(state.copyWith(drafts: {...state.drafts}));
  }

  void removeExercise(int day, String exerciseId) {
    state.drafts[day]?.workout.items.removeWhere(
      (i) => i.exerciseId == exerciseId,
    );
    emit(state.copyWith(drafts: {...state.drafts}));
  }

  void addStretch(int day, Exercise e) {
    final draft = state.drafts[day];
    if (draft == null ||
        draft.workout.stretches.any((i) => i.exerciseId == e.id)) {
      return;
    }
    draft.workout.stretches.add(
      PlanItem(e.id, stretchSets, stretchHoldSec, restSec: 0),
    );
    draft.reasons[e.id] = 'Adicionado por você';
    emit(state.copyWith(drafts: {...state.drafts}));
  }

  void removeStretch(int day, String exerciseId) {
    state.drafts[day]?.workout.stretches.removeWhere(
      (i) => i.exerciseId == exerciseId,
    );
    emit(state.copyWith(drafts: {...state.drafts}));
  }

  void removeItem(int day, int index) {
    state.drafts[day]?.workout.items.removeAt(index);
    emit(state.copyWith(drafts: {...state.drafts}));
  }

  void removeDraft(int day) =>
      emit(state.copyWith(drafts: {...state.drafts}..remove(day)));

  bool hasConflicts() => state.drafts.values.any(
    (d) =>
        (d.workout.items.isNotEmpty || d.workout.stretches.isNotEmpty) &&
        _workouts.state.forWeekday(d.workout.weekday!).isNotEmpty,
  );

  /// Modo manual: garante um treino (vazio) para cada dia escolhido, com o foco
  /// do dia, e tira os dos dias que saíram. Não mexe no que já foi adicionado.
  void ensureManualDrafts() {
    final drafts = {...state.drafts};
    var changed = false;
    for (final d in days) {
      final focus = focusById(state.focusFor(d));
      final cur = drafts[d];
      if (cur == null) {
        drafts[d] = DayDraft(
          Workout(
            '${DateTime.now().microsecondsSinceEpoch}-$d',
            '${focus.label} - ${weekdayNames[d - 1]}',
            [],
            day: focus.id,
            weekday: d,
          ),
          {},
        );
        changed = true;
      } else if (cur.workout.day != focus.id) {
        cur.workout
          ..day = focus.id
          ..name = '${focus.label} - ${weekdayNames[d - 1]}';
        changed = true;
      }
    }
    final before = drafts.length;
    drafts.removeWhere((d, _) => !days.contains(d));
    if (changed || drafts.length != before) {
      emit(state.copyWith(drafts: drafts));
    }
  }

  /// Dias escolhidos que ainda não têm nenhum exercício (não dá para salvar).
  List<int> get emptyDays => [
    for (final e in state.drafts.entries)
      if (e.value.workout.items.isEmpty) e.key,
  ]..sort();

  /// Algum rascunho tem exercício ou alongamento para salvar?
  bool get hasContent => state.drafts.values.any(
    (d) => d.workout.items.isNotEmpty || d.workout.stretches.isNotEmpty,
  );

  /// Salva os rascunhos como treinos e limpa o planejador.
  int commit({required bool replaceDays}) {
    final list = state.drafts.values
        .map((d) => d.workout)
        .where((w) => w.items.isNotEmpty || w.stretches.isNotEmpty)
        .toList();
    _workouts.saveAll(list, replaceDays: replaceDays);
    emit(state.copyWith(drafts: const {}));
    return list.length;
  }
}

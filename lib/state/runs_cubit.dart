import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/utils/format.dart';
import '../core/utils/run_format.dart';
import '../data/storage/key_value_store.dart';
import '../domain/running/run_plans.dart';
import '../models/run.dart';
import 'progress_cubit.dart';

const _runsKey = 'runs';
const _planKey = 'run_plan';

/// Corrida em andamento, gravada a cada poucos segundos. Se o navegador fechar
/// a página no meio, dá para continuar de onde parou. Fica fora do backup.
const liveRunKey = 'run_live';

class RunsState {
  final List<RunEntry> runs; // do mais recente para o mais antigo
  final String? planId;
  final Set<int> doneSessions; // índices em RunPlan.sessions

  const RunsState({
    this.runs = const [],
    this.planId,
    this.doneSessions = const {},
  });

  RunPlan? get plan => planById(planId);

  /// Próxima sessão do plano (null sem plano ou com o plano concluído).
  int? get nextSession {
    final p = plan;
    if (p == null) return null;
    for (var i = 0; i < p.sessions.length; i++) {
      if (!doneSessions.contains(i)) return i;
    }
    return null;
  }

  static DateTime weekStart(DateTime d) =>
      dateOnly(d).subtract(Duration(days: d.weekday - 1));

  /// Corridas da semana (segunda a domingo) que contém [ref].
  List<RunEntry> inWeek(DateTime ref) {
    final from = weekStart(ref);
    final to = from.add(const Duration(days: 7));
    return [
      for (final r in runs)
        if (!r.date.isBefore(from) && r.date.isBefore(to)) r,
    ];
  }

  double get weekKm => inWeek(DateTime.now()).fold(0.0, (a, r) => a + r.km);
  int get weekSeconds =>
      inWeek(DateTime.now()).fold(0, (a, r) => a + r.seconds);

  /// Quilômetros das últimas [n] semanas, da mais antiga para a atual.
  List<double> weeklyKm(int n) {
    final now = DateTime.now();
    return [
      for (var i = n - 1; i >= 0; i--)
        inWeek(
          now.subtract(Duration(days: 7 * i)),
        ).fold(0.0, (a, r) => a + r.km),
    ];
  }

  double get totalKm => runs.fold(0.0, (a, r) => a + r.km);

  /// Melhor ritmo (s/km) entre corridas de pelo menos 1 km.
  double? get bestPace {
    final paces = [
      for (final r in runs)
        if (r.km >= 1 && r.paceSecPerKm != null) r.paceSecPerKm!,
    ];
    return paces.isEmpty ? null : paces.reduce((a, b) => a < b ? a : b);
  }

  double get longestKm => runs.fold(0.0, (a, r) => r.km > a ? r.km : a);
}

/// Corridas registradas e o plano de treino de corrida.
class RunsCubit extends Cubit<RunsState> {
  final KeyValueStore _store;
  final ProgressCubit _progress;
  RunsCubit(this._store, this._progress) : super(const RunsState());

  void load() {
    final plan = _store.readMap(_planKey);
    emit(
      RunsState(
        runs: _sorted(_store.readList(_runsKey, RunEntry.fromJson)),
        planId: plan['id'] as String?,
        doneSessions: {...?(plan['done'] as List?)?.cast<int>()},
      ),
    );
  }

  List<RunEntry> _sorted(List<RunEntry> l) =>
      [...l]..sort((a, b) => b.date.compareTo(a.date));

  void _save(List<RunEntry> runs, String? planId, Set<int> done) {
    _store.writeList(_runsKey, runs.map((r) => r.toJson()));
    _store.writeMap(_planKey, {'id': ?planId, 'done': done.toList()..sort()});
    emit(RunsState(runs: runs, planId: planId, doneSessions: done));
  }

  static String activityName(RunEntry r) => 'Corrida · ${formatKm(r.km)} km';

  /// Guarda a corrida e, se veio de uma sessão do plano, marca como feita.
  void add(RunEntry run, {int? planSession}) {
    final done = {...state.doneSessions, ?planSession};
    _save(_sorted([run, ...state.runs]), state.planId, done);
    // a corrida conta no calendário de constância e na sequência
    _progress.logActivity(
      run.date,
      activityName(run),
      (run.seconds / 60).round(),
    );
  }

  void delete(String id) {
    final run = state.runs.where((r) => r.id == id).firstOrNull;
    if (run == null) return;
    _save(
      [
        for (final r in state.runs)
          if (r.id != id) r,
      ],
      state.planId,
      state.doneSessions,
    );
    _progress.removeActivity(run.date, activityName(run));
  }

  /// Corrida que ficou em andamento (nula se não há).
  Map<String, dynamic>? get liveRun {
    final m = _store.readMap(liveRunKey);
    return m.isEmpty ? null : m;
  }

  void saveLive(Map<String, dynamic> data) => _store.writeMap(liveRunKey, data);

  void clearLive() {
    _store.remove(liveRunKey);
    // reconstrói a aba (o aviso de "corrida em andamento" some)
    emit(
      RunsState(
        runs: state.runs,
        planId: state.planId,
        doneSessions: state.doneSessions,
      ),
    );
  }

  void selectPlan(String id) => _save(state.runs, id, <int>{});

  void clearPlan() => _save(state.runs, null, <int>{});
}

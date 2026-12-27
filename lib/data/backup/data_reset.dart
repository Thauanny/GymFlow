import '../storage/key_value_store.dart';
import 'backup_service.dart' show backupKeys;

/// O que "Apagar dados" pode remover.
enum ResetScope {
  workouts,
  progress,
  workoutsAndProgress,
  weight,
  runs,
  equipment,
  motion,
  volley,
  all,
}

/// A semana, os planos anteriores, a divisão por dia e o ciclo de evolução.
const _workoutKeys = [
  'workouts',
  'train_days',
  'workout_history',
  'day_settings',
  'evolution_cycle',
];

/// Treinos feitos (calendário, constância, histórico) e as cargas usadas.
const _progressKeys = ['logs', 'loads'];

const _weightKeys = ['weights'];

/// Corridas registradas e o plano de corrida.
const _runKeys = ['runs', 'run_plan'];

/// Equipamentos, halteres e aparelhos a evitar.
const _equipmentKeys = ['equip2', 'dumbbells', 'avoid_items'];

/// Sessões da análise de movimento (a altura e os limites ficam).
const _motionKeys = ['motion_sessions'];

/// Vôlei: jogadores cadastrados, peladas e o convite aberto neste aparelho.
const _volleyKeys = [
  'volley_players',
  'volley_peladas',
  'volley_link',
  'volley_organizer',
];

/// Apaga partes dos dados salvos e manda o app recarregar o estado.
class DataResetService {
  final KeyValueStore _store;
  final void Function() _onReset;

  /// Apaga os arquivos da análise (quadros e vídeos guardados no app).
  final Future<void> Function() _clearMotionFiles;

  DataResetService(
    this._store,
    this._onReset, {
    Future<void> Function()? clearMotionFiles,
  }) : _clearMotionFiles = clearMotionFiles ?? _noFiles;

  static Future<void> _noFiles() async {}

  Future<void> reset(ResetScope scope) async {
    final keys = switch (scope) {
      ResetScope.workouts => _workoutKeys,
      ResetScope.progress => _progressKeys,
      ResetScope.workoutsAndProgress => [..._workoutKeys, ..._progressKeys],
      ResetScope.weight => _weightKeys,
      ResetScope.runs => _runKeys,
      ResetScope.equipment => _equipmentKeys,
      ResetScope.motion => _motionKeys,
      ResetScope.volley => _volleyKeys,
      ResetScope.all => backupKeys,
    };
    for (final key in keys) {
      await _store.remove(key);
    }
    if (scope == ResetScope.motion || scope == ResetScope.all) {
      await _clearMotionFiles();
    }
    _onReset();
  }
}

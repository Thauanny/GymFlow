import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;

import '../ai/gemini/gemini_settings.dart';
import '../ai/relevance_ranker.dart';
import '../ai/semantic_ranker_factory.dart';
import '../data/alternatives_service.dart';
import '../data/exercise_repository.dart';
import '../data/dbx_exercises.dart';
import '../data/gif_catalog.dart';
import '../data/motion/motion_files.dart';
import '../data/motion/motion_store.dart';
import '../data/storage/change_tracking_store.dart';
import '../data/storage/key_value_store.dart';
import '../data/storage/scoped_store.dart';
import '../domain/training/workout_generator.dart';
import '../data/backup/backup_service.dart';
import '../data/backup/data_reset.dart';
import 'catalog_cubit.dart';
import 'coach_cubit.dart';
import 'equipment_cubit.dart';
import 'nav_cubit.dart';
import '../domain/training/plan_evolver.dart';
import 'plan_actions.dart';
import 'planner_cubit.dart';
import 'progress_cubit.dart';
import 'runs_cubit.dart';
import 'theme_cubit.dart';
import 'volley_cubit.dart';
import 'workouts_cubit.dart';

/// Monta o grafo de dependências e os Blocs, e os provê para a árvore de widgets.
class AppDependencies {
  final KeyValueStore store;
  final GifCatalog gifs;
  final AlternativesService alternatives;
  final PlanActions planActions;
  final BackupService backup;
  final DataResetService dataReset;
  final CatalogCubit catalog;
  final EquipmentCubit equipment;
  final WorkoutsCubit workouts;
  final ProgressCubit progress;
  final RunsCubit runs;
  final PlannerCubit planner;
  final ThemeCubit theme;
  final GeminiSettingsCubit gemini;
  final CoachCubit coach;
  final VolleyCubit volley;
  final MotionStore motion;
  final NavCubit nav = NavCubit();

  AppDependencies._({
    required this.store,
    required this.gifs,
    required this.alternatives,
    required this.planActions,
    required this.backup,
    required this.dataReset,
    required this.catalog,
    required this.equipment,
    required this.workouts,
    required this.progress,
    required this.runs,
    required this.planner,
    required this.theme,
    required this.gemini,
    required this.coach,
    required this.volley,
    required this.motion,
  });

  /// [geminiHttp]: cliente HTTP do Gemini (os testes passam um falso).
  static Future<AppDependencies> create({http.Client? geminiHttp}) async {
    // toda gravação de dados do app conta como alteração sem backup
    BackupService? backupRef;
    final raw = ChangeTrackingStore(
      await PrefsStore.open(),
      tracks: isTrackedBackupKey,
      onChange: () => backupRef?.markChanged(),
    );
    // Dados de treino vão para o espaço do aluno ativo (modo personal); o
    // resto (tema, Gemini, backup) é do aparelho.
    final store = ScopedStore(raw, scoped: isWorkspaceKey);
    final gifs = GifCatalog();
    final catalog = CatalogCubit(ExerciseRepository());
    final equipment = EquipmentCubit(store, catalog);
    final workouts = WorkoutsCubit(store);
    final progress = ProgressCubit(store);
    final runs = RunsCubit(store, progress);
    final gemini = GeminiSettingsCubit(raw, httpClient: geminiHttp);
    final planner = PlannerCubit(
      store,
      equipment,
      workouts,
      progress,
      gifs,
      WorkoutGenerator(),
      KeywordRanker(),
      createSemanticRanker(),
      gemini: gemini.client,
    );
    final theme = ThemeCubit(raw);
    // O vôlei é do organizador do aparelho: lê do armazenamento cru.
    final volley = VolleyCubit(raw);
    late final CoachCubit coach;
    // depois de importar, apagar dados ou trocar de aluno, recarrega o estado
    void reload() {
      coach.load(); // primeiro: decide de qual espaço os demais leem
      equipment.load();
      workouts.load();
      progress.load();
      runs.load();
      planner.load();
      theme.load();
      volley.load();
    }

    coach = CoachCubit(raw, store, workouts, workspaceKeys, reload);
    final backup = BackupService(raw, reload);
    backupRef = backup;
    final deps = AppDependencies._(
      store: store,
      gifs: gifs,
      alternatives: AlternativesService(gifs, () => catalog.state.exercises),
      catalog: catalog,
      equipment: equipment,
      workouts: workouts,
      progress: progress,
      runs: runs,
      planner: planner,
      planActions: PlanActions(
        store,
        catalog,
        workouts,
        progress,
        planner,
        PlanEvolver(),
      ),
      theme: theme,
      gemini: gemini,
      backup: backup,
      dataReset: DataResetService(
        store,
        reload,
        clearMotionFiles: clearMotionFiles,
      ),
      coach: coach,
      volley: volley,
      motion: MotionStore(store),
    );
    await deps._load();
    return deps;
  }

  Future<void> _load() async {
    await gifs.load();
    await catalog.load();
    coach.load();
    // Exercícios que só existem no índice de GIFs também entram nos treinos.
    catalog.addExtra(
      exercisesFromGifIndex(gifs.alts, catalog.state.exercises, gifs),
    );
    equipment.load();
    workouts.load();
    progress.load();
    runs.load();
    planner.load();
    theme.load();
    gemini.load();
    volley.load();
  }

  /// Provê serviços e Blocs para [child].
  Widget provide({required Widget child}) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider.value(value: gifs),
      RepositoryProvider.value(value: alternatives),
      RepositoryProvider.value(value: planActions),
      RepositoryProvider.value(value: backup),
      RepositoryProvider.value(value: dataReset),
      RepositoryProvider.value(value: motion),
    ],
    child: MultiBlocProvider(
      providers: [
        BlocProvider.value(value: catalog),
        BlocProvider.value(value: equipment),
        BlocProvider.value(value: workouts),
        BlocProvider.value(value: progress),
        BlocProvider.value(value: runs),
        BlocProvider.value(value: planner),
        BlocProvider.value(value: theme),
        BlocProvider.value(value: gemini),
        BlocProvider.value(value: nav),
        BlocProvider.value(value: coach),
        BlocProvider.value(value: volley),
      ],
      child: child,
    ),
  );
}

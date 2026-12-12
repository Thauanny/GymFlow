/// Análise corporal e de movimento a partir de pontos de pose.
///
/// Núcleo em Dart puro: não depende de câmera, detector nem rede. Um
/// adaptador (ver `mlkit.dart`) converte a saída do detector em
/// [PoseFrame]; o analisador do perfil devolve métricas, fase, reps e a
/// avaliação; `coach/` monta o pedido para um LLM.
///
/// Outras entradas da lib:
/// - `package:gymflow_motion/widgets.dart`: esqueleto, painel e curvas.
/// - `package:gymflow_motion/mlkit.dart`: ML Kit + câmera + vídeo (só mobile).
library;

export 'src/analysis/analyzers/gait_analyzer.dart';
export 'src/analysis/analyzers/hold_analyzer.dart';
export 'src/analysis/analyzers/motion_analyzer.dart';
export 'src/analysis/analyzers/rep_analyzer.dart';
export 'src/analysis/body_view.dart';
export 'src/analysis/form_check.dart';
export 'src/analysis/live_coach.dart';
export 'src/analysis/movement_profile.dart';
export 'src/analysis/position_gate.dart';
export 'src/analysis/profiles/hold_gait_profiles.dart';
export 'src/analysis/profiles/lower_profiles.dart';
export 'src/analysis/profiles/metrics.dart';
export 'src/analysis/profiles/pull_profiles.dart';
export 'src/analysis/profiles/push_profiles.dart';
export 'src/analysis/rep_report.dart';
export 'src/calibration/body_scale.dart';
export 'src/calibration/view_detector.dart';
export 'src/catalog/movement_catalog.dart';
export 'src/coach/coach_request.dart';
export 'src/coach/movement_skill.dart';
export 'src/coach/skills.dart';
export 'src/equipment/bar_estimator.dart';
export 'src/filters/one_euro_filter.dart';
export 'src/math/geometry.dart';
export 'src/math/vec2.dart';
export 'src/pose/body_landmark.dart';
export 'src/pose/pose_frame.dart';
export 'src/reps/rep_counter.dart';
export 'src/training/pose_classifier.dart';
export 'src/training/rep_labels.dart';

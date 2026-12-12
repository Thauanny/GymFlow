import '../calibration/view_detector.dart';
import '../pose/body_landmark.dart';
import '../reps/rep_counter.dart';
import 'analyzers/gait_analyzer.dart';
import 'analyzers/hold_analyzer.dart';
import 'analyzers/motion_analyzer.dart';
import 'analyzers/rep_analyzer.dart';
import 'body_view.dart';
import 'form_check.dart';

/// Padrões de movimento. Cada exercício do catálogo aponta para um.
enum MovementPattern {
  horizontalPush,
  verticalPush,
  squat,
  hipHinge,
  lunge,
  verticalPull,
  horizontalPull,
  elbowIsolation,
  hipExtension,
  isometricHold,
  gait,
}

/// Uma medida calculada a cada quadro.
class MetricDef {
  final String key, label, unit;
  final double Function(BodyView v) compute;

  /// Mostrar no painel ao vivo.
  final bool showLive;

  const MetricDef(
    this.key,
    this.label,
    this.compute, {
    this.unit = '°',
    this.showLive = false,
  });
}

/// Base de todo perfil de análise.
sealed class MovementProfile {
  final String id, name;
  final MovementPattern pattern;
  final CameraView view;

  /// Articulações (do lado visível) necessárias para analisar o quadro.
  final List<BodyJoint> requiredJoints;
  final List<MetricDef> metrics;

  /// Instruções de enquadramento mostradas antes de começar.
  final String setupHint;

  const MovementProfile({
    required this.id,
    required this.name,
    required this.pattern,
    required this.view,
    required this.requiredJoints,
    required this.metrics,
    required this.setupHint,
  });

  MotionAnalyzer createAnalyzer({double userHeightCm = 170});

  MetricDef? metric(String key) =>
      metrics.where((m) => m.key == key).firstOrNull;
}

/// Qual fase da rep é a de força (concêntrica).
enum LoadPhase { eccentric, concentric }

/// Exercício contado por repetições.
class RepProfile extends MovementProfile {
  /// Chave da métrica usada para contar as reps.
  final String repSignal;
  final RepSignalConfig repConfig;

  /// Ponto cuja velocidade é mostrada (m/s).
  final BodyJoint speedJoint;
  final List<FormCheck> checks;

  /// O que é a "ida" (sair da posição inicial) neste exercício.
  final LoadPhase away;

  /// Rótulos das fases para a tela (ex.: "Descendo" / "Subindo").
  final String awayLabel, backLabel, startLabel;

  const RepProfile({
    required super.id,
    required super.name,
    required super.pattern,
    required super.view,
    required super.requiredJoints,
    required super.metrics,
    required super.setupHint,
    required this.repSignal,
    required this.repConfig,
    required this.speedJoint,
    required this.checks,
    this.away = LoadPhase.eccentric,
    this.awayLabel = 'Descendo',
    this.backLabel = 'Subindo',
    this.startLabel = 'Pronto',
  });

  /// A fase concêntrica (de força) desta rep.
  RepPhase get concentricPhase =>
      away == LoadPhase.concentric ? RepPhase.away : RepPhase.back;

  String phaseLabel(RepPhase p) => switch (p) {
    RepPhase.setup => 'Posicione-se',
    RepPhase.start => startLabel,
    RepPhase.away => awayLabel,
    RepPhase.back => backLabel,
  };

  /// Cópia com limites ajustados (calibração pelo personal).
  /// [thresholds]: id da verificação → novo limite.
  RepProfile withThresholds(Map<String, double> thresholds) {
    if (thresholds.isEmpty) return this;
    return RepProfile(
      id: id,
      name: name,
      pattern: pattern,
      view: view,
      requiredJoints: requiredJoints,
      metrics: metrics,
      setupHint: setupHint,
      repSignal: repSignal,
      repConfig: repConfig,
      speedJoint: speedJoint,
      away: away,
      awayLabel: awayLabel,
      backLabel: backLabel,
      startLabel: startLabel,
      checks: [
        for (final c in checks)
          thresholds[c.id] != null && c.threshold != null
              ? c.withThreshold(thresholds[c.id]!)
              : c,
      ],
    );
  }

  @override
  MotionAnalyzer createAnalyzer({double userHeightCm = 170}) =>
      RepAnalyzer(this, userHeightCm: userHeightCm);
}

/// Exercício isométrico (prancha): mede tempo na posição e tempo com a
/// técnica correta.
class HoldProfile extends MovementProfile {
  /// Regras avaliadas continuamente enquanto a pessoa está na posição.
  final List<BandCheck> checks;

  /// A pessoa está na posição do exercício?
  final bool Function(BodyView v) inPosition;

  const HoldProfile({
    required super.id,
    required super.name,
    required super.view,
    required super.requiredJoints,
    required super.metrics,
    required super.setupHint,
    required this.checks,
    required this.inPosition,
  }) : super(pattern: MovementPattern.isometricHold);

  @override
  MotionAnalyzer createAnalyzer({double userHeightCm = 170}) =>
      HoldAnalyzer(this, userHeightCm: userHeightCm);
}

enum GaitMode { walk, run }

/// Caminhada ou corrida filmada de lado (esteira ou passando pela câmera).
class GaitProfile extends MovementProfile {
  final GaitMode mode;

  /// Cadência considerada boa (passos/min).
  final double minCadence, maxCadence;

  /// Flexão mínima do joelho no balanço (perna "dura" abaixo disso).
  final double minSwingKneeFlexion;
  final double maxTrunkLean;

  /// Diferença máxima entre o tempo de passo esquerdo e direito (%).
  final double maxAsymmetryPct;

  /// Corrida: canela máxima à frente no contato (overstriding), em graus.
  final double? maxShinAngleAtContact;

  /// Corrida: oscilação vertical máxima do quadril por passada (cm).
  final double? maxVerticalOscillationCm;

  const GaitProfile({
    required super.id,
    required super.name,
    required super.requiredJoints,
    required super.metrics,
    required super.setupHint,
    required this.mode,
    required this.minCadence,
    required this.maxCadence,
    required this.minSwingKneeFlexion,
    required this.maxTrunkLean,
    required this.maxAsymmetryPct,
    this.maxShinAngleAtContact,
    this.maxVerticalOscillationCm,
  }) : super(pattern: MovementPattern.gait, view: CameraView.side);

  @override
  MotionAnalyzer createAnalyzer({double userHeightCm = 170}) =>
      GaitAnalyzer(this, userHeightCm: userHeightCm);
}

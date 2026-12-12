import '../../calibration/view_detector.dart';
import '../../reps/rep_counter.dart';
import '../body_view.dart';
import '../form_check.dart';
import '../movement_profile.dart';
import 'metrics.dart';

double _elbowBelowShoulder(BodyView v) => v.belowCm(M.el, M.sh);

/// Remada curvada (barra ou halteres), filmada de lado.
/// Início = braços estendidos; a "ida" é puxar (concêntrica).
const rowProfile = RepProfile(
  id: 'row',
  name: 'Remada curvada',
  pattern: MovementPattern.horizontalPull,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do quadril, a 2–3 m. '
      'Cabeça e braço no quadro; com tronco e quadril, avalia a postura.',
  requiredJoints: [M.sh, M.el, M.wr],
  metrics: [
    MetricDef('elbow', 'Cotovelo', M.elbow, showLive: true),
    MetricDef('trunk', 'Inclinação do tronco', M.trunkLean, showLive: true),
    MetricDef(
      'elbowBelowShoulder',
      'Cotovelo abaixo do ombro',
      _elbowBelowShoulder,
      unit: ' cm',
    ),
  ],
  repSignal: 'elbow',
  repConfig: RepSignalConfig(startThreshold: 145, minExcursion: 30),
  speedJoint: M.wr,
  away: LoadPhase.concentric,
  awayLabel: 'Puxando',
  backLabel: 'Descendo',
  startLabel: 'Braços estendidos',
  checks: [
    MomentCheck(
      id: 'pull',
      label: 'Puxada completa',
      metric: 'elbowBelowShoulder',
      moment: RepMoment.turn,
      max: 8,
      unit: ' cm',
      cueAbove: 'Puxe até o cotovelo chegar na linha do tronco.',
      weight: 3,
    ),
    StabilityCheck(
      id: 'trunk',
      label: 'Tronco parado',
      metric: 'trunk',
      maxRange: 10,
      cue: 'Mantenha o tronco parado: sem dar impulso com o corpo.',
      weight: 3,
    ),
    MomentCheck(
      id: 'extension',
      label: 'Braços estendidos embaixo',
      metric: 'elbow',
      moment: RepMoment.end,
      min: 150,
      cueBelow: 'Estenda os braços por completo antes da próxima puxada.',
    ),
    TempoCheck(
      id: 'tempo',
      label: 'Descida',
      segment: TempoSegment.back,
      minSeconds: 0.8,
      cueTooFast: 'Desça o peso controlando, não solte.',
    ),
  ],
);

/// Rosca bíceps (barra, halter, martelo), filmada de lado.
/// Início = braço estendido; a "ida" é subir (concêntrica).
const curlProfile = RepProfile(
  id: 'curl',
  name: 'Rosca bíceps',
  pattern: MovementPattern.elbowIsolation,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do peito, a 2 m. '
      'Cabeça, ombro e braço no quadro (não só o braço); com o tronco, avalia o balanço.',
  requiredJoints: [M.sh, M.el, M.wr],
  metrics: [
    MetricDef('elbow', 'Cotovelo', M.elbow, showLive: true),
    MetricDef('upperArm', 'Braço x vertical', M.upperArmTilt, showLive: true),
    MetricDef('trunk', 'Inclinação do tronco', M.trunkLean),
  ],
  repSignal: 'elbow',
  repConfig: RepSignalConfig(startThreshold: 140, minExcursion: 40),
  speedJoint: M.wr,
  away: LoadPhase.concentric,
  awayLabel: 'Subindo',
  backLabel: 'Descendo',
  startLabel: 'Braço estendido',
  checks: [
    MomentCheck(
      id: 'top',
      label: 'Contração no topo',
      metric: 'elbow',
      moment: RepMoment.turn,
      max: 55,
      cueAbove: 'Suba até contrair bem o bíceps.',
      weight: 2,
    ),
    MomentCheck(
      id: 'bottom',
      label: 'Braço estendido embaixo',
      metric: 'elbow',
      moment: RepMoment.end,
      min: 150,
      cueBelow: 'Estenda o braço por completo embaixo.',
      weight: 2,
    ),
    StabilityCheck(
      id: 'elbow_still',
      label: 'Cotovelo parado',
      metric: 'upperArm',
      maxRange: 15,
      cue: 'Cotovelo parado ao lado do corpo; só o antebraço se move.',
      weight: 3,
    ),
    StabilityCheck(
      id: 'swing',
      label: 'Sem balanço',
      metric: 'trunk',
      maxRange: 10,
      cue: 'Sem balançar o tronco; reduza a carga se precisar.',
      weight: 2,
    ),
    TempoCheck(
      id: 'tempo',
      label: 'Descida',
      segment: TempoSegment.back,
      minSeconds: 0.8,
      cueTooFast: 'Desça controlando, em pelo menos 1 segundo.',
    ),
  ],
);

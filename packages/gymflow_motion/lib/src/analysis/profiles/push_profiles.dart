import '../../calibration/view_detector.dart';
import '../../reps/rep_counter.dart';
import '../form_check.dart';
import '../movement_profile.dart';
import 'metrics.dart';

// Limites iniciais (literatura / prática de treinamento). Serão calibrados
// com as reps marcadas pelos personais (ver ThresholdCalibrator).

/// Flexão de braço, filmada de lado.
const pushUpProfile = RepProfile(
  id: 'push_up',
  name: 'Flexão de braço',
  pattern: MovementPattern.horizontalPush,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do chão, a 2–3 m. '
      'Cabeça e braço no quadro; com quadril e pés, avalia a linha do corpo.',
  requiredJoints: [M.sh, M.el, M.wr],
  metrics: [
    MetricDef('elbow', 'Cotovelo', M.elbow, showLive: true),
    MetricDef('bodyLine', 'Linha do corpo', M.bodyLine, showLive: true),
    MetricDef('hipOffset', 'Quadril fora da linha', M.hipSag, unit: ' cm'),
  ],
  repSignal: 'elbow',
  repConfig: RepSignalConfig(startThreshold: 150, minExcursion: 30),
  speedJoint: M.sh,
  startLabel: 'Travado',
  checks: [
    MomentCheck(
      id: 'depth',
      label: 'Cotovelo no fundo',
      metric: 'elbow',
      moment: RepMoment.turn,
      max: 90,
      cueAbove: 'Desça mais: dobre o cotovelo até pelo menos 90°.',
      weight: 3,
    ),
    MomentCheck(
      id: 'lockout',
      label: 'Braços estendidos no topo',
      metric: 'elbow',
      moment: RepMoment.end,
      min: 160,
      cueBelow: 'Estenda totalmente os braços no topo.',
      weight: 2,
    ),
    BandCheck(
      id: 'hips',
      label: 'Quadril alinhado',
      metric: 'hipOffset',
      min: -7,
      max: 5,
      unit: ' cm',
      cueAbove: 'O quadril está caindo: contraia abdômen e glúteos.',
      cueBelow: 'Quadril alto demais: alinhe com ombros e tornozelos.',
      weight: 3,
    ),
    TempoCheck(
      id: 'tempo',
      label: 'Descida',
      segment: TempoSegment.away,
      minSeconds: 0.8,
      cueTooFast: 'Desça de forma controlada, em pelo menos 1 segundo.',
    ),
  ],
);

/// Supino (barra ou halteres), filmado de lado.
const benchPressProfile = RepProfile(
  id: 'bench_press',
  name: 'Supino',
  pattern: MovementPattern.horizontalPush,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do banco, a 2–3 m. '
      'Cabeça, ombro, cotovelo e punho no quadro.',
  requiredJoints: [M.sh, M.el, M.wr],
  metrics: [
    MetricDef('elbow', 'Cotovelo', M.elbow, showLive: true),
    MetricDef('forearm', 'Antebraço x vertical', M.forearmTilt, showLive: true),
    MetricDef('barToShoulder', 'Barra x ombro', M.barToShoulder, unit: ' cm'),
    MetricDef('hipHeight', 'Altura do quadril', M.hipHeight, unit: ' cm'),
  ],
  repSignal: 'elbow',
  repConfig: RepSignalConfig(startThreshold: 150, minExcursion: 30),
  speedJoint: M.wr,
  startLabel: 'Travado',
  checks: [
    MomentCheck(
      id: 'depth',
      label: 'Barra até o peito',
      metric: 'elbow',
      moment: RepMoment.turn,
      max: 95,
      cueAbove: 'Desça a barra até encostar no peito.',
      weight: 3,
    ),
    MomentCheck(
      id: 'lockout',
      label: 'Braços estendidos no topo',
      metric: 'elbow',
      moment: RepMoment.end,
      min: 160,
      cueBelow: 'Estenda os braços por completo no topo.',
      weight: 2,
    ),
    MomentCheck(
      id: 'forearm',
      label: 'Antebraço vertical no fundo',
      metric: 'forearm',
      moment: RepMoment.turn,
      max: 20,
      cueAbove:
          'Antebraço inclinado no fundo: ajuste a pegada ou toque a barra '
          'mais perto da linha do mamilo.',
      weight: 2,
    ),
    MomentCheck(
      id: 'bar_over_shoulder',
      label: 'Barra sobre o ombro no topo',
      metric: 'barToShoulder',
      moment: RepMoment.end,
      max: 8,
      unit: ' cm',
      cueAbove: 'Termine com a barra alinhada acima do ombro.',
    ),
    StabilityCheck(
      id: 'hips',
      label: 'Glúteo no banco',
      metric: 'hipHeight',
      maxRange: 3,
      unit: ' cm',
      cue: 'Mantenha o glúteo apoiado no banco durante a subida.',
      weight: 2,
    ),
    TempoCheck(
      id: 'tempo',
      label: 'Descida',
      segment: TempoSegment.away,
      minSeconds: 0.8,
      cueTooFast: 'Desça a barra controlando, sem quicar no peito.',
    ),
  ],
);

/// Desenvolvimento em pé (barra ou halteres), filmado de lado.
/// Início = barra na altura dos ombros; a "ida" é empurrar (concêntrica).
const overheadPressProfile = RepProfile(
  id: 'overhead_press',
  name: 'Desenvolvimento',
  pattern: MovementPattern.verticalPush,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do peito, a 2–3 m. '
      'Cabeça e braço inteiro no quadro, inclusive com a barra no alto; '
      'com o tronco, avalia a inclinação.',
  requiredJoints: [M.sh, M.el, M.wr],
  metrics: [
    MetricDef('elbow', 'Cotovelo', M.elbow, showLive: true),
    MetricDef('trunk', 'Inclinação do tronco', M.trunkLean, showLive: true),
    MetricDef('knee', 'Joelho', M.knee),
    MetricDef(
      'barToMidfoot',
      'Barra x meio do pé',
      M.barToMidfoot,
      unit: ' cm',
    ),
  ],
  repSignal: 'elbow',
  repConfig: RepSignalConfig(
    startThreshold: 120,
    awayIsLower: false,
    minExcursion: 30,
  ),
  speedJoint: M.wr,
  away: LoadPhase.concentric,
  awayLabel: 'Empurrando',
  backLabel: 'Descendo',
  startLabel: 'Na posição',
  checks: [
    MomentCheck(
      id: 'lockout',
      label: 'Braços travados em cima',
      metric: 'elbow',
      moment: RepMoment.turn,
      min: 165,
      cueBelow: 'Estenda os braços por completo acima da cabeça.',
      weight: 3,
    ),
    MomentCheck(
      id: 'bar_path',
      label: 'Barra sobre o meio do pé',
      metric: 'barToMidfoot',
      moment: RepMoment.turn,
      max: 8,
      unit: ' cm',
      cueAbove:
          'Termine com a barra sobre o meio do pé: passe a cabeça por baixo dela.',
      weight: 2,
    ),
    BandCheck(
      id: 'trunk',
      label: 'Tronco firme',
      metric: 'trunk',
      max: 12,
      cueAbove: 'Não jogue o tronco para trás: contraia glúteos e abdômen.',
      weight: 2,
    ),
    BandCheck(
      id: 'legs',
      label: 'Pernas estendidas',
      metric: 'knee',
      min: 160,
      cueBelow: 'Mantenha os joelhos estendidos (usar as pernas é push press).',
    ),
    MomentCheck(
      id: 'depth',
      label: 'Barra volta ao ombro',
      metric: 'elbow',
      moment: RepMoment.end,
      max: 100,
      cueAbove: 'Desça a barra até a altura dos ombros.',
    ),
  ],
);

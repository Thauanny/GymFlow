import '../../calibration/view_detector.dart';
import '../../reps/rep_counter.dart';
import '../body_view.dart';
import '../form_check.dart';
import '../movement_profile.dart';
import 'metrics.dart';

double _torsoVsShin(BodyView v) => M.trunkLean(v) - M.shinLean(v);
double _hipBelowKnee(BodyView v) => v.belowCm(M.hp, M.kn);
double _hipLineOffset(BodyView v) => v.offsetFromLineCm(M.hp, M.sh, M.kn);

/// Agachamento (livre, goblet, peso do corpo), filmado de lado.
/// Joelho passando da ponta do pé é normal e NÃO é verificado.
const squatProfile = RepProfile(
  id: 'squat',
  name: 'Agachamento',
  pattern: MovementPattern.squat,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do quadril, a 2–3 m. '
      'Basta quadril, joelho e pé no quadro; com o tronco também, '
      'avalia a inclinação.',
  requiredJoints: [M.hp, M.kn, M.an],
  metrics: [
    MetricDef('knee', 'Joelho', M.knee, showLive: true),
    MetricDef('hip', 'Quadril', M.hip, showLive: true),
    MetricDef(
      'hipBelowKnee',
      'Quadril abaixo do joelho',
      _hipBelowKnee,
      unit: ' cm',
    ),
    MetricDef('torsoLean', 'Inclinação do tronco', M.trunkLean, showLive: true),
    MetricDef('torsoVsShin', 'Tronco − canela', _torsoVsShin),
    MetricDef('heelY', 'Altura do calcanhar', M.heelHeight, unit: ' cm'),
  ],
  repSignal: 'knee',
  repConfig: RepSignalConfig(startThreshold: 155, minExcursion: 35),
  speedJoint: M.hp,
  startLabel: 'Em pé',
  checks: [
    MomentCheck(
      id: 'depth',
      label: 'Profundidade',
      metric: 'hipBelowKnee',
      moment: RepMoment.turn,
      min: -2,
      unit: ' cm',
      cueBelow: 'Agache mais: leve o quadril até a linha do joelho.',
      weight: 3,
    ),
    MomentCheck(
      id: 'torso',
      label: 'Tronco x canela no fundo',
      metric: 'torsoVsShin',
      moment: RepMoment.turn,
      max: 20,
      cueAbove: 'Peito mais aberto: o tronco está inclinando demais à frente.',
      weight: 2,
    ),
    StabilityCheck(
      id: 'heel',
      label: 'Calcanhar no chão',
      metric: 'heelY',
      maxRange: 3,
      unit: ' cm',
      cue: 'Mantenha o calcanhar apoiado; jogue o peso para o meio do pé.',
      weight: 2,
    ),
    MomentCheck(
      id: 'lockout',
      label: 'Extensão no topo',
      metric: 'knee',
      moment: RepMoment.end,
      min: 165,
      cueBelow: 'Termine a rep em pé, com joelhos e quadril estendidos.',
    ),
    TempoCheck(
      id: 'tempo',
      label: 'Descida',
      segment: TempoSegment.away,
      minSeconds: 0.8,
      cueTooFast: 'Controle a descida, não despenque.',
    ),
  ],
);

/// Stiff / levantamento romeno / good morning: dobradiça de quadril.
const hipHingeProfile = RepProfile(
  id: 'hip_hinge',
  name: 'Stiff / Romeno',
  pattern: MovementPattern.hipHinge,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do quadril, a 2–3 m. '
      'Cabeça, ombro, quadril e joelho no quadro; com a barra e os pés, '
      'avalia o trajeto da barra.',
  requiredJoints: [M.sh, M.hp, M.kn],
  metrics: [
    MetricDef('hip', 'Quadril', M.hip, showLive: true),
    MetricDef('knee', 'Joelho', M.knee, showLive: true),
    MetricDef(
      'barToMidfoot',
      'Barra x meio do pé',
      M.barToMidfoot,
      unit: ' cm',
      showLive: true,
    ),
    MetricDef('hipH', 'Altura do quadril', M.hipHeight, unit: ' cm'),
    MetricDef('shoulderH', 'Altura do ombro', M.shoulderHeight, unit: ' cm'),
    MetricDef('trunk', 'Inclinação do tronco', M.trunkLean),
  ],
  repSignal: 'hip',
  repConfig: RepSignalConfig(startThreshold: 160, minExcursion: 30),
  speedJoint: M.hp,
  startLabel: 'Em pé',
  checks: [
    MomentCheck(
      id: 'depth',
      label: 'Amplitude do quadril',
      metric: 'hip',
      moment: RepMoment.turn,
      max: 110,
      cueAbove:
          'Leve o quadril mais para trás até sentir alongar os posteriores.',
    ),
    BandCheck(
      id: 'knees',
      label: 'Joelhos quase estendidos',
      metric: 'knee',
      min: 140,
      cueBelow:
          'Não agache: o movimento vem do quadril, joelhos só destravados.',
      weight: 2,
    ),
    BandCheck(
      id: 'bar_path',
      label: 'Barra rente às pernas',
      metric: 'barToMidfoot',
      max: 12,
      unit: ' cm',
      cueAbove: 'Mantenha a barra encostada nas pernas o tempo todo.',
      weight: 3,
    ),
    CoordinationCheck(
      id: 'hips_first',
      label: 'Quadril e ombros sobem juntos',
      leader: 'hipH',
      follower: 'shoulderH',
      maxRatio: 1.6,
      cue:
          'Suba quadril e ombros juntos; não deixe o quadril disparar na frente.',
      weight: 2,
    ),
    MomentCheck(
      id: 'lockout',
      label: 'Quadril estendido no fim',
      metric: 'hip',
      moment: RepMoment.end,
      min: 165,
      cueBelow: 'Termine em pé, com o quadril totalmente estendido.',
    ),
    TempoCheck(
      id: 'tempo',
      label: 'Descida',
      segment: TempoSegment.away,
      minSeconds: 1.0,
      cueTooFast: 'Desça devagar, sentindo o alongamento.',
    ),
  ],
);

/// Afundo / passada / búlgaro, filmado de lado.
const lungeProfile = RepProfile(
  id: 'lunge',
  name: 'Afundo',
  pattern: MovementPattern.lunge,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do quadril, a 2–3 m. '
      'Basta quadril, joelho e pé da perna da frente no quadro.',
  requiredJoints: [M.hp, M.kn, M.an],
  metrics: [
    MetricDef('frontKnee', 'Joelho da frente', M.frontKnee, showLive: true),
    MetricDef('trunk', 'Inclinação do tronco', M.trunkLean, showLive: true),
  ],
  repSignal: 'frontKnee',
  repConfig: RepSignalConfig(startThreshold: 150, minExcursion: 30),
  speedJoint: M.hp,
  startLabel: 'Em pé',
  checks: [
    MomentCheck(
      id: 'depth',
      label: 'Joelho da frente a ~90°',
      metric: 'frontKnee',
      moment: RepMoment.turn,
      max: 100,
      cueAbove: 'Desça mais, até o joelho da frente chegar perto de 90°.',
      weight: 3,
    ),
    BandCheck(
      id: 'trunk',
      label: 'Tronco ereto',
      metric: 'trunk',
      max: 15,
      cueAbove: 'Mantenha o tronco ereto, peito aberto.',
      weight: 2,
    ),
    TempoCheck(
      id: 'tempo',
      label: 'Descida',
      segment: TempoSegment.away,
      minSeconds: 0.7,
      cueTooFast: 'Desça controlando, sem bater o joelho no chão.',
    ),
  ],
);

/// Hip thrust / ponte de glúteo. Início = quadril embaixo; a "ida" é
/// subir o quadril (concêntrica).
const hipThrustProfile = RepProfile(
  id: 'hip_thrust',
  name: 'Hip thrust / Ponte',
  pattern: MovementPattern.hipExtension,
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do banco, a 2 m. '
      'Cabeça, ombro, quadril e joelho no quadro; com os pés, avalia a canela.',
  requiredJoints: [M.sh, M.hp, M.kn],
  metrics: [
    MetricDef('hip', 'Quadril', M.hip, showLive: true),
    MetricDef('shin', 'Canela x vertical', M.shinLean, showLive: true),
    MetricDef(
      'hipLine',
      'Quadril x linha ombro–joelho',
      _hipLineOffset,
      unit: ' cm',
    ),
  ],
  repSignal: 'hip',
  repConfig: RepSignalConfig(
    startThreshold: 140,
    awayIsLower: false,
    minExcursion: 25,
  ),
  speedJoint: M.hp,
  away: LoadPhase.concentric,
  awayLabel: 'Subindo',
  backLabel: 'Descendo',
  startLabel: 'Embaixo',
  checks: [
    MomentCheck(
      id: 'lockout',
      label: 'Quadril estendido no topo',
      metric: 'hip',
      moment: RepMoment.turn,
      min: 165,
      cueBelow:
          'Suba até alinhar ombros, quadril e joelhos, contraindo o glúteo.',
      weight: 3,
    ),
    MomentCheck(
      id: 'arch',
      label: 'Sem arquear a lombar',
      metric: 'hipLine',
      moment: RepMoment.turn,
      min: -4,
      unit: ' cm',
      cueBelow:
          'Não arqueie a lombar no topo: queixo para baixo, costelas fechadas.',
      weight: 2,
    ),
    MomentCheck(
      id: 'shin',
      label: 'Canela vertical no topo',
      metric: 'shin',
      moment: RepMoment.turn,
      max: 15,
      cueAbove: 'Ajuste os pés: a canela deve ficar na vertical no topo.',
    ),
  ],
);

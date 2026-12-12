import '../../calibration/view_detector.dart';
import '../../pose/body_landmark.dart';
import '../body_view.dart';
import '../form_check.dart';
import '../movement_profile.dart';
import 'metrics.dart';

double _shoulderOverElbow(BodyView v) => v.horizontalCm(v.p(M.sh), v.p(M.el));

/// Corpo deitado (tronco perto da horizontal) e razoavelmente reto.
bool _plankPosition(BodyView v) {
  final t = M.trunkLean(v);
  return t > 55 && t < 125 && M.bodyLine(v) > 140;
}

/// Prancha (antebraços ou braços estendidos), filmada de lado.
const plankProfile = HoldProfile(
  id: 'plank',
  name: 'Prancha',
  view: CameraView.side,
  setupHint:
      'Celular de lado, na altura do chão, a 2–3 m. '
      'Corpo inteiro no quadro, da cabeça aos pés.',
  requiredJoints: [M.sh, M.el, M.hp, M.an],
  metrics: [
    MetricDef('bodyLine', 'Linha do corpo', M.bodyLine, showLive: true),
    MetricDef(
      'hipOffset',
      'Quadril fora da linha',
      M.hipSag,
      unit: ' cm',
      showLive: true,
    ),
    MetricDef(
      'shoulderOverElbow',
      'Ombro x cotovelo',
      _shoulderOverElbow,
      unit: ' cm',
    ),
  ],
  inPosition: _plankPosition,
  checks: [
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
    BandCheck(
      id: 'shoulders',
      label: 'Ombros sobre os cotovelos',
      metric: 'shoulderOverElbow',
      max: 10,
      unit: ' cm',
      cueAbove: 'Posicione os cotovelos logo abaixo dos ombros.',
    ),
  ],
);

double _kneeFlexL(BodyView v) => M.kneeFlexion(v, BodySide.left);
double _kneeFlexR(BodyView v) => M.kneeFlexion(v, BodySide.right);

const _gaitMetrics = [
  MetricDef('trunkLean', 'Inclinação do tronco', M.trunkLean, showLive: true),
  MetricDef('kneeFlexL', 'Flexão joelho esq.', _kneeFlexL, showLive: true),
  MetricDef('kneeFlexR', 'Flexão joelho dir.', _kneeFlexR, showLive: true),
];

/// Caminhada, filmada de lado (esteira ou passando pela câmera).
/// Referências: flexão do joelho no balanço ~60° em adultos saudáveis;
/// cadência usual 100–120 passos/min.
const walkProfile = GaitProfile(
  id: 'walk',
  name: 'Caminhada',
  mode: GaitMode.walk,
  setupHint:
      'Celular de lado, na altura do quadril, a 3–4 m (ou na lateral da '
      'esteira). Corpo inteiro no quadro, as duas pernas visíveis.',
  requiredJoints: [M.sh, M.hp, M.kn, M.an],
  metrics: _gaitMetrics,
  minCadence: 90,
  maxCadence: 135,
  minSwingKneeFlexion: 50,
  maxTrunkLean: 10,
  maxAsymmetryPct: 10,
);

/// Corrida, filmada de lado (de preferência na esteira).
/// Referências: aumentar a cadência 5–10% reduz a carga no joelho
/// (Heiderscheit et al., 2011); canela quase vertical no contato.
const runProfile = GaitProfile(
  id: 'run',
  name: 'Corrida',
  mode: GaitMode.run,
  setupHint:
      'Celular de lado da esteira, na altura do quadril, a 2–3 m. '
      'Corpo inteiro no quadro, as duas pernas visíveis.',
  requiredJoints: [M.sh, M.hp, M.kn, M.an],
  metrics: _gaitMetrics,
  minCadence: 155,
  maxCadence: 200,
  minSwingKneeFlexion: 70,
  maxTrunkLean: 15,
  maxAsymmetryPct: 8,
  maxShinAngleAtContact: 15,
  maxVerticalOscillationCm: 10,
);

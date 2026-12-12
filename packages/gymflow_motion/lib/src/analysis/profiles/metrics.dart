import 'dart:math' as math;

import '../../pose/body_landmark.dart';
import '../body_view.dart';

/// Métricas reutilizadas pelos perfis. Ângulos em graus, distâncias em cm.
abstract final class M {
  static const sh = BodyJoint.shoulder,
      el = BodyJoint.elbow,
      wr = BodyJoint.wrist,
      hp = BodyJoint.hip,
      kn = BodyJoint.knee,
      an = BodyJoint.ankle,
      he = BodyJoint.heel;

  static double elbow(BodyView v) => v.angle(sh, el, wr);
  static double knee(BodyView v) => v.angle(hp, kn, an);
  static double hip(BodyView v) => v.angle(sh, hp, kn);

  /// Linha ombro–quadril–tornozelo (180° = reta).
  static double bodyLine(BodyView v) => v.angle(sh, hp, an);

  /// Quadril fora da reta ombro→tornozelo; positivo = caído.
  static double hipSag(BodyView v) => v.offsetFromLineCm(hp, sh, an);

  /// Tronco em relação à vertical (0° = em pé).
  static double trunkLean(BodyView v) => v.tilt(hp, sh);

  /// Canela em relação à vertical.
  static double shinLean(BodyView v) => v.tilt(an, kn);

  /// Antebraço em relação à vertical.
  static double forearmTilt(BodyView v) => v.tilt(el, wr);

  /// Braço (ombro→cotovelo) em relação à vertical.
  static double upperArmTilt(BodyView v) => v.tilt(el, sh);

  static double hipHeight(BodyView v) => v.heightCm(v.p(hp));
  static double shoulderHeight(BodyView v) => v.heightCm(v.p(sh));

  /// Altura do calcanhar (NaN se não visível).
  static double heelHeight(BodyView v) =>
      v.likelihood(he) < 0.5 ? double.nan : v.heightCm(v.p(he));

  /// Distância horizontal da barra até o meio do pé.
  static double barToMidfoot(BodyView v) => v.horizontalCm(v.bar, v.midfoot);

  /// Distância horizontal da barra até o ombro.
  static double barToShoulder(BodyView v) => v.horizontalCm(v.bar, v.p(sh));

  /// Joelho mais dobrado entre os dois lados (perna da frente no afundo).
  static double frontKnee(BodyView v) => math.min(
    v.angleOn(BodySide.left, hp, kn, an),
    v.angleOn(BodySide.right, hp, kn, an),
  );

  /// Flexão do joelho (0 = estendido) de um lado.
  static double kneeFlexion(BodyView v, BodySide s) =>
      180 - v.angleOn(s, hp, kn, an);
}

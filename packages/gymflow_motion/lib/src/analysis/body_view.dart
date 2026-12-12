import '../calibration/body_scale.dart';
import '../equipment/bar_estimator.dart';
import '../math/geometry.dart';
import '../math/vec2.dart';
import '../pose/body_landmark.dart';
import '../pose/pose_frame.dart';

const _nan = Vec2(double.nan, double.nan);

/// Visão do corpo de um quadro já suavizado, resolvida para o lado
/// visível e com escala em cm. É o que as métricas dos perfis recebem.
class BodyView {
  final PoseFrame frame;
  final BodySide side;
  final BodyScale scale;

  const BodyView(this.frame, this.side, this.scale);

  BodySide get otherSide =>
      side == BodySide.left ? BodySide.right : BodySide.left;

  /// Articulação do lado visível.
  Vec2 p(BodyJoint j) => pOn(j, side);

  /// Articulação de um lado específico.
  Vec2 pOn(BodyJoint j, BodySide s) => frame[j.on(s)]?.xy ?? _nan;

  double likelihood(BodyJoint j) => frame.likelihoodOf(j.on(side));
  double likelihoodOn(BodyJoint j, BodySide s) => frame.likelihoodOf(j.on(s));

  /// Ângulo no vértice [b] (ex.: angle(shoulder, elbow, wrist) = cotovelo).
  double angle(BodyJoint a, BodyJoint b, BodyJoint c) =>
      angleAt(p(a), p(b), p(c));

  double angleOn(BodySide s, BodyJoint a, BodyJoint b, BodyJoint c) =>
      angleAt(pOn(a, s), pOn(b, s), pOn(c, s));

  /// Inclinação do segmento [from]→[to] em relação à vertical.
  double tilt(BodyJoint from, BodyJoint to) =>
      angleFromVertical(p(from), p(to));

  /// Diferença vertical em cm: positivo = [a] está mais baixo que [b].
  double belowCm(BodyJoint a, BodyJoint b) => scale.toCm(p(a).y - p(b).y);

  /// Altura em cm (positivo = mais alto na imagem); só faz sentido em
  /// diferenças entre quadros.
  double heightCm(Vec2 point) => -scale.toCm(point.y);

  /// Distância horizontal em cm (sem sinal).
  double horizontalCm(Vec2 a, Vec2 b) => scale.toCm((a.x - b.x).abs());

  /// Desvio em cm de [joint] em relação à reta [a]→[b];
  /// positivo = abaixo da reta (ex.: quadril caído na prancha).
  double offsetFromLineCm(BodyJoint joint, BodyJoint a, BodyJoint b) =>
      scale.toCm(signedOffsetFromLine(p(joint), p(a), p(b)));

  /// Posição estimada da barra/halter na mão visível.
  Vec2 get bar => estimateBar(p(BodyJoint.elbow), p(BodyJoint.wrist));

  /// Meio do pé (entre tornozelo e ponta do pé).
  Vec2 get midfoot {
    final a = p(BodyJoint.ankle), f = p(BodyJoint.footIndex);
    return likelihood(BodyJoint.footIndex) < 0.3 ? a : (a + f) / 2;
  }

  /// +1 se a pessoa olha para a direita da imagem, −1 para a esquerda
  /// (nariz à frente da orelha).
  int get facing {
    final nose = frame[BodyLandmark.nose], ear = frame[BodyJoint.ear.on(side)];
    if (nose == null || ear == null) return 1;
    return nose.x >= ear.x ? 1 : -1;
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

/// De lado, o ML Kit dá probabilidade alta também para o braço escondido
/// atrás do corpo. O lado certo é o que fica para onde a pessoa olha.
PoseFrame _side({required bool facingRight, required int i}) {
  Landmark p(double x, double y, [double l = .99]) =>
      Landmark(x, y, likelihood: l);
  final dir = facingRight ? 1.0 : -1.0;
  // o lado escondido vem com probabilidade até maior (como no aparelho)
  final near = facingRight ? BodySide.right : BodySide.left;
  final far = facingRight ? BodySide.left : BodySide.right;
  return PoseFrame(
    timestamp: Duration(milliseconds: 33 * i),
    imageWidth: 720,
    imageHeight: 960,
    landmarks: {
      BodyLandmark.nose: p(360 + 40 * dir, 200),
      BodyJoint.ear.on(near): p(350, 205),
      BodyJoint.ear.on(far): p(355, 205, .6),
      BodyJoint.shoulder.on(near): p(350, 300, .9),
      BodyJoint.elbow.on(near): p(350, 420, .9),
      BodyJoint.wrist.on(near): p(350 + 60 * dir, 380, .9),
      BodyJoint.hip.on(near): p(350, 560, .9),
      BodyJoint.shoulder.on(far): p(355, 300),
      BodyJoint.elbow.on(far): p(360, 420),
      BodyJoint.wrist.on(far): p(360, 520),
      BodyJoint.hip.on(far): p(355, 560),
    },
  );
}

void main() {
  for (final right in [true, false]) {
    test('olhando para a ${right ? 'direita' : 'esquerda'}: '
        'escolhe o lado voltado para a câmera', () {
      final v = ViewDetector();
      for (var i = 0; i < 20; i++) {
        v.observe(_side(facingRight: right, i: i));
      }
      expect(v.side, right ? BodySide.right : BodySide.left);
      expect(v.view, CameraView.side);
    });
  }

  test('lado travado errado troca quando ela se vira', () {
    final v = ViewDetector();
    for (var i = 0; i < 20; i++) {
      v.observe(_side(facingRight: false, i: i));
    }
    expect(v.side, BodySide.left);
    for (var i = 20; i < 60; i++) {
      v.observe(_side(facingRight: true, i: i));
    }
    expect(v.side, BodySide.right);
  });
}

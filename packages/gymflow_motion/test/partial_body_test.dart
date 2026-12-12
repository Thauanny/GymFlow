import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import 'support/synthetic.dart';

/// Só parte do corpo no quadro: os pontos que faltam somem (como quando
/// saem da imagem) ou vêm com confiança baixa e posição inventada.
List<PoseFrame> without(
  List<PoseFrame> frames,
  Set<BodyJoint> gone, {
  bool asGuess = false,
}) => [
  for (final f in frames)
    f.copyWith(
      landmarks: {
        for (final e in f.landmarks.entries)
          if (!gone.any((j) => j.left == e.key))
            e.key: e.value
          else if (asGuess)
            // fora da imagem, confiança baixa: o ML Kit "chuta" o ponto
            e.key: Landmark(e.value.x, f.imageHeight + 400, likelihood: .1),
      },
    ),
];

void main() {
  test('agachamento só com as pernas: conta e avalia o que dá', () {
    final frames = without(
      squatFrames(angleCurve(reps: 3, top: 175, bottom: 45)),
      {BodyJoint.shoulder, BodyJoint.elbow, BodyJoint.wrist},
    );
    final s = squatProfile.createAnalyzer().analyzeAll(frames);
    expect(s.reps, hasLength(3));
    final first = s.reps.first;
    expect(first.results.firstWhere((c) => c.id == 'depth').passed, isTrue);
    // o tronco não aparece: a verificação dele fica fora da nota
    expect(
      first.results.where((c) => c.skipped).map((c) => c.id),
      contains('torso'),
    );
  });

  test('flexão sem os pés no quadro (pontos chutados) ainda conta', () {
    final frames = without(
      pushUpFrames(angleCurve(reps: 2, top: 172, bottom: 70)),
      {BodyJoint.ankle, BodyJoint.heel, BodyJoint.footIndex, BodyJoint.knee},
      asGuess: true,
    );
    final s = pushUpProfile.createAnalyzer().analyzeAll(frames);
    expect(s.reps, hasLength(2));
    final hips = s.reps.first.results.firstWhere((c) => c.id == 'hips');
    expect(hips.skipped, isTrue, reason: 'linha do corpo precisa do tornozelo');
  });

  test('ponto ausente dá ângulo NaN, não 0°', () {
    const nan = Vec2(double.nan, double.nan);
    expect(angleAt(nan, const Vec2(0, 0), const Vec2(1, 0)).isNaN, isTrue);
    expect(angleFromVertical(nan, const Vec2(0, 0)).isNaN, isTrue);
  });

  test('escala usa a coxa quando o tronco não aparece', () {
    final scale = BodyScale.fromHeight(170)
      ..observeSegment(
        const Vec2(0, 0),
        const Vec2(0, 170),
        BodyScale.thighRatio,
      );
    // coxa ≈ 0,245 × 170 = 41,7 cm medida em 170 px
    expect(scale.toCm(170), closeTo(41.65, .1));
  });
}

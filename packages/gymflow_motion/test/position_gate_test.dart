import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import 'support/synthetic.dart';

PoseFrame without(PoseFrame f, Set<BodyLandmark> drop) => f.copyWith(
  landmarks: {
    for (final e in f.landmarks.entries)
      if (!drop.contains(e.key)) e.key: e.value,
  },
);

void main() {
  final still = curlFrames(List.filled(60, 165.0)); // 2 s parado

  test('enquadrado e parado: libera depois do tempo', () {
    final g = PositionGate(curlProfile);
    PositionStatus? s;
    for (final f in still.take(10)) {
      s = g.update(f);
    }
    expect(s!.ready, isFalse);
    expect(s.items[PositionItem.body], isTrue);
    for (final f in still.skip(10)) {
      s = g.update(f);
    }
    expect(s!.ready, isTrue);
    expect(s.message, contains('Pronto'));
  });

  test('sem cabeça: pede para se afastar e não libera', () {
    final g = PositionGate(curlProfile);
    PositionStatus? s;
    for (final f in still) {
      s = g.update(
        without(f, {
          BodyLandmark.nose,
          BodyLandmark.leftEar,
          BodyLandmark.rightEar,
        }),
      );
    }
    expect(s!.ready, isFalse);
    expect(s.message, contains('cabeça'));
  });

  test('punho fora do quadro: diz o que falta', () {
    final g = PositionGate(curlProfile);
    PositionStatus? s;
    for (final f in still) {
      s = g.update(
        without(f, {BodyLandmark.leftWrist, BodyLandmark.rightWrist}),
      );
    }
    expect(s!.ready, isFalse);
    expect(s.message, contains('punho'));
  });

  test('agachamento pede o corpo inteiro', () {
    expect(PositionGate(squatProfile).fullBody, isTrue);
    expect(PositionGate(curlProfile).fullBody, isFalse);
  });
}

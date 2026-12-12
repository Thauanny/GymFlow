import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import 'support/synthetic.dart';

/// Todos os avisos ao vivo que apareceram durante a série.
Set<String> liveCuesOf(MovementProfile p, List<PoseFrame> frames) {
  final a = p.createAnalyzer();
  return {for (final f in frames) ...a.process(f).liveCues};
}

void main() {
  test('flexão limpa: nenhum aviso ao vivo', () {
    final cues = liveCuesOf(
      pushUpProfile,
      pushUpFrames(angleCurve(reps: 2, top: 172, bottom: 70)),
    );
    expect(cues, isEmpty);
  });

  test('quadril caindo: avisa durante a rep, antes de ela terminar', () {
    final frames = pushUpFrames(
      angleCurve(reps: 1, top: 172, bottom: 70),
      sagPx: 45,
    );
    final a = pushUpProfile.createAnalyzer();
    Duration? firstCue, repDone;
    for (final f in frames) {
      final s = a.process(f);
      if (s.liveCues.isNotEmpty) firstCue ??= f.timestamp;
      if (s.completedRep != null) repDone ??= f.timestamp;
    }
    expect(firstCue, isNotNull);
    expect(firstCue! < (repDone ?? frames.last.timestamp), isTrue);
  });

  test('agachamento raso: "agache mais" já na virada', () {
    final cues = liveCuesOf(
      squatProfile,
      squatFrames(angleCurve(reps: 1, top: 175, bottom: 110)),
    );
    expect(cues.any((c) => c.contains('Agache mais')), isTrue);
  });

  test('rosca com balanço do tronco: avisa ao vivo', () {
    final cues = liveCuesOf(
      curlProfile,
      curlFrames(angleCurve(reps: 1, top: 165, bottom: 45), swingDeg: 20),
    );
    expect(cues, isNotEmpty);
  });

  test('só o braço, sem cabeça no quadro: não rastreia nem conta', () {
    final a = curlProfile.createAnalyzer();
    var reps = 0, tracked = 0;
    for (final f in curlFrames(angleCurve(reps: 3, top: 165, bottom: 45))) {
      final noHead = f.copyWith(
        landmarks: {
          for (final e in f.landmarks.entries)
            if (e.key != BodyLandmark.nose &&
                e.key != BodyLandmark.leftEar &&
                e.key != BodyLandmark.rightEar)
              e.key: e.value,
        },
      );
      final s = a.process(noHead);
      if (s.tracking) tracked++;
      if (s.completedRep != null) reps++;
    }
    expect(tracked, 0);
    expect(reps, 0);
  });

  test('de frente para a câmera: detecta a vista e não corrige', () {
    PoseFrame facing(PoseFrame f, {required bool front}) {
      final sh = f[BodyLandmark.leftShoulder]!;
      return f.copyWith(
        landmarks: {
          ...f.landmarks,
          BodyLandmark.leftEar: Landmark(sh.x - 40, sh.y - 60, likelihood: .9),
          if (front)
            BodyLandmark.rightEar: Landmark(
              sh.x + 40,
              sh.y - 60,
              likelihood: .9,
            ),
          BodyLandmark.nose: Landmark(
            front ? sh.x : sh.x + 70,
            sh.y - 55,
            likelihood: .9,
          ),
        },
      );
    }

    final frames = curlFrames(
      angleCurve(reps: 1, top: 165, bottom: 45),
      swingDeg: 20,
    );
    final a = curlProfile.createAnalyzer();
    final cues = <String>{};
    MotionSnapshot? last;
    for (final f in frames) {
      last = a.process(facing(f, front: true));
      cues.addAll(last.liveCues);
    }
    expect(last!.view, CameraView.front);
    expect(cues, isEmpty);

    final b = curlProfile.createAnalyzer();
    for (final f in frames) {
      last = b.process(facing(f, front: false));
    }
    expect(last!.view, CameraView.side);
  });
}

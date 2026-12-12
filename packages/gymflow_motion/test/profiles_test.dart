import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import 'support/synthetic.dart';

CheckResult check(RepReport r, String id) =>
    r.results.firstWhere((c) => c.id == id);

void main() {
  group('flexão', () {
    SessionReport run(List<PoseFrame> frames) =>
        pushUpProfile.createAnalyzer().analyzeAll(frames);

    test('3 reps bem executadas passam em tudo', () {
      final s = run(pushUpFrames(angleCurve(reps: 3, top: 172, bottom: 70)));
      expect(s.reps, hasLength(3));
      for (final r in s.reps) {
        expect(
          r.failed,
          isEmpty,
          reason: r.failed.map((f) => f.summary).join(),
        );
        expect(r.score, 100);
      }
    });

    test('quadril caído é apontado com a dica certa', () {
      final s = run(
        pushUpFrames(angleCurve(reps: 2, top: 172, bottom: 70), sagPx: 45),
      );
      expect(s.reps, hasLength(2));
      final hips = check(s.reps.first, 'hips');
      expect(hips.passed, isFalse);
      expect(hips.cue, contains('caindo'));
      expect(s.reps.first.mainCue, isNotNull);
    });

    test('flexão rasa conta a rep mas reprova a profundidade', () {
      final s = run(pushUpFrames(angleCurve(reps: 2, top: 172, bottom: 112)));
      expect(s.reps, hasLength(2));
      expect(check(s.reps.first, 'depth').passed, isFalse);
      expect(s.reps.first.score, lessThan(100));
    });

    test('descida rápida demais reprova o ritmo', () {
      final s = run(
        pushUpFrames(angleCurve(reps: 1, top: 172, bottom: 70, downS: 0.4)),
      );
      expect(check(s.reps.single, 'tempo').passed, isFalse);
    });

    test('ao vivo: fase e velocidade', () {
      final a = pushUpProfile.createAnalyzer();
      final frames = pushUpFrames(angleCurve(reps: 1, top: 172, bottom: 70));
      final snaps = frames.map(a.process).toList();
      expect(snaps.any((s) => s.phase == RepPhase.away), isTrue);
      expect(snaps.any((s) => s.phase == RepPhase.back), isTrue);
      expect(snaps.any((s) => s.direction == MoveDirection.down), isTrue);
      expect(snaps.first.side, BodySide.left);
      expect(snaps.first.view, CameraView.side);
    });
  });

  group('agachamento', () {
    SessionReport run(List<PoseFrame> frames) =>
        squatProfile.createAnalyzer().analyzeAll(frames);

    test('agachamento profundo passa', () {
      final s = run(squatFrames(angleCurve(reps: 2, top: 175, bottom: 45)));
      expect(s.reps, hasLength(2));
      for (final r in s.reps) {
        expect(
          r.failed,
          isEmpty,
          reason: r.failed.map((f) => f.summary).join(),
        );
      }
    });

    test('agachamento raso reprova a profundidade', () {
      final s = run(squatFrames(angleCurve(reps: 2, top: 175, bottom: 110)));
      expect(s.reps, hasLength(2));
      expect(check(s.reps.first, 'depth').passed, isFalse);
    });

    test('tronco caindo à frente é apontado', () {
      final s = run(
        squatFrames(angleCurve(reps: 1, top: 175, bottom: 45), extraLean: 35),
      );
      expect(check(s.reps.single, 'torso').passed, isFalse);
    });

    test('sem calcanhar visível a verificação fica fora da nota', () {
      final frames = squatFrames(angleCurve(reps: 1, top: 175, bottom: 45))
          .map(
            (f) => f.copyWith(
              landmarks: {...f.landmarks}..remove(BodyLandmark.leftHeel),
            ),
          )
          .toList();
      final r = run(frames).reps.single;
      expect(check(r, 'heel').skipped, isTrue);
      expect(r.score, 100);
    });
  });
}

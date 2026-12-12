import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow/data/backup/backup_service.dart';
import 'package:gymflow/data/motion/motion_store.dart';
import 'package:gymflow/data/storage/key_value_store.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../packages/gymflow_motion/test/support/synthetic.dart';

void main() {
  SessionReport pushUps() => pushUpProfile.createAnalyzer().analyzeAll(
    pushUpFrames(angleCurve(reps: 2, top: 172, bottom: 70), sagPx: 45),
  );

  test('sessão, marcação e limites vão e voltam do armazenamento', () async {
    final store = MotionStore(MemoryStore());
    final s = MotionSession.fromReport(
      pushUps(),
      id: 'a',
      source: MotionSource.video,
      framesFile: 'a.json',
    );
    await store.save(s);
    await store.save(s.copyWith(labels: {1: const RepLabel.correct()}));

    final back = store.byId('a')!;
    expect(store.sessions(), hasLength(1));
    expect(back.reps, 2);
    expect(back.cues.first, contains('caindo'));
    expect(back.features[1]!.turn['elbow'], isNotNull);
    expect(back.labels[1]!.verdict, RepVerdict.correct);
    expect(store.labeledReps(), hasLength(1));

    await store.setThreshold('push_up', 'depth', 100);
    final tuned = store.tuned(pushUpProfile) as RepProfile;
    expect(tuned.checks.firstWhere((c) => c.id == 'depth').threshold, 100);
    await store.resetThresholds('push_up');
    expect(store.thresholds(), isEmpty);
  });

  test('sessões e altura são do aluno; limites são do aparelho', () {
    expect(isWorkspaceKey(motionSessionsKey), isTrue);
    expect(isWorkspaceKey(motionHeightKey), isTrue);
    expect(isWorkspaceKey(motionThresholdsKey), isFalse);
    expect(backupKeys, contains(motionThresholdsKey));
  });
}

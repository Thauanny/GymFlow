import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import 'support/synthetic.dart';

CheckResult check(RepReport r, String id) =>
    r.results.firstWhere((c) => c.id == id);

CheckResult sessionCheck(SessionReport s, String id) =>
    s.results.firstWhere((c) => c.id == id);

void main() {
  group('integridade dos perfis', () {
    for (final p in allProfiles) {
      test(p.id, () {
        final keys = p.metrics.map((m) => m.key).toSet();
        final checkIds = <String>{};
        if (p is RepProfile) {
          expect(keys, contains(p.repSignal));
          for (final c in p.checks) {
            checkIds.add(c.id);
            final metrics = switch (c) {
              MomentCheck(:final metric) => [metric],
              BandCheck(:final metric) => [metric],
              StabilityCheck(:final metric) => [metric],
              CoordinationCheck(:final leader, :final follower) => [
                leader,
                follower,
              ],
              TempoCheck() => <String>[],
            };
            for (final m in metrics) {
              expect(keys, contains(m), reason: '${c.id} usa $m');
            }
          }
        } else if (p is HoldProfile) {
          for (final c in p.checks) {
            checkIds.add(c.id);
            expect(keys, contains(c.metric));
          }
        } else {
          checkIds.addAll([
            'cadence',
            'knee_swing',
            'trunk',
            'symmetry',
            'overstride',
            'bounce',
          ]);
        }
        final skill = movementSkills[p.id];
        expect(skill, isNotNull, reason: 'sem skill');
        for (final e in skill!.errors) {
          if (e.checkId != null) expect(checkIds, contains(e.checkId));
        }
        expect(skill.render(p), contains(p.name));
      });
    }
  });

  group('rosca (ida = concêntrica)', () {
    final curve = angleCurve(
      reps: 3,
      top: 165,
      bottom: 40,
      downS: 0.9,
      upS: 1.2,
    );

    test('execução limpa passa', () {
      final s = curlProfile.createAnalyzer().analyzeAll(curlFrames(curve));
      expect(s.reps, hasLength(3));
      for (final r in s.reps) {
        expect(
          r.failed,
          isEmpty,
          reason: r.failed.map((f) => f.summary).join(),
        );
      }
    });

    test('balanço do tronco é apontado', () {
      final s = curlProfile.createAnalyzer().analyzeAll(
        curlFrames(curve, swingDeg: 20),
      );
      final r = s.reps.first;
      expect(check(r, 'swing').passed, isFalse);
    });

    test('cotovelo indo para frente só no topo é pego (ao vivo e no fim)', () {
      // nos quadros com o braço mais dobrado, o cotovelo avança 25°
      final frames = [
        for (final f in curlFrames(curve))
          () {
            final sh = f[BodyLandmark.leftShoulder]!;
            final el = f[BodyLandmark.leftElbow]!;
            final wr = f[BodyLandmark.leftWrist]!;
            final angle = angleAt(sh.xy, el.xy, wr.xy);
            if (angle > 70) return f;
            final d = el.xy - sh.xy;
            const a = 25 * 3.141592653589793 / 180;
            final rot = Vec2(
              d.x * math.cos(a) - d.y * math.sin(a),
              d.x * math.sin(a) + d.y * math.cos(a),
            );
            // gira o braço para frente (+x), mantendo o antebraço
            final rot2 = Vec2(
              d.x * math.cos(-a) - d.y * math.sin(-a),
              d.x * math.sin(-a) + d.y * math.cos(-a),
            );
            final pick = (sh.xy + rot).x > (sh.xy + rot2).x ? rot : rot2;
            final ne = sh.xy + pick, shift = ne - el.xy;
            return f.copyWith(
              landmarks: {
                ...f.landmarks,
                BodyLandmark.leftElbow: Landmark(ne.x, ne.y, likelihood: .99),
                BodyLandmark.leftWrist: Landmark(
                  wr.x + shift.x,
                  wr.y + shift.y,
                  likelihood: .99,
                ),
              },
            );
          }(),
      ];
      final a = curlProfile.createAnalyzer();
      final live = <String>{};
      for (final f in frames) {
        live.addAll(a.process(f).liveCues);
      }
      final r = a.finish().reps.first;
      expect(check(r, 'elbow_still').passed, isFalse);
      expect(live.any((c) => c.contains('Cotovelo')), isTrue);
    });

    test('um quadro com o ponto errado não reprova a rep', () {
      // detector "pula" o cotovelo em 2 quadros (ponto chutado)
      final frames = curlFrames(curve);
      for (final i in [20, 21]) {
        final f = frames[i];
        final e = f[BodyLandmark.leftElbow]!;
        frames[i] = f.copyWith(
          landmarks: {
            ...f.landmarks,
            BodyLandmark.leftElbow: Landmark(
              e.x + 120,
              e.y - 80,
              likelihood: .9,
            ),
          },
        );
      }
      final r = curlProfile.createAnalyzer().analyzeAll(frames).reps.first;
      expect(check(r, 'elbow_still').passed, isTrue);
    });
  });

  test('hip thrust começa embaixo e conta cada subida', () {
    final s = hipThrustProfile.createAnalyzer().analyzeAll(
      hipThrustFrames(angleCurve(reps: 4, top: 100, bottom: 178)),
    );
    expect(s.reps, hasLength(4));
    final r = s.reps.first;
    expect(check(r, 'lockout').passed, isTrue);
    expect(check(r, 'arch').passed, isTrue);
    expect(check(r, 'shin').passed, isTrue);
  });

  group('prancha', () {
    List<PoseFrame> hold({double sag = 0}) =>
        pushUpFrames(List.filled(5 * fps, 172.0), sagPx: sag);

    test('prancha alinhada conta tempo bom', () {
      final s = plankProfile.createAnalyzer().analyzeAll(hold());
      expect(s.stats['tempo_s'], greaterThan(4.5));
      expect(s.stats['pct_bom'], greaterThan(95));
      expect(sessionCheck(s, 'hips').passed, isTrue);
    });

    test('quadril caído: dica ao vivo e reprovação', () {
      final a = plankProfile.createAnalyzer();
      final snaps = hold(sag: 45).map(a.process).toList();
      expect(snaps.last.liveCues.join(), contains('caindo'));
      final s = a.finish();
      expect(sessionCheck(s, 'hips').passed, isFalse);
      expect(s.stats['pct_bom'], lessThan(10));
    });
  });

  group('marcha', () {
    test('caminhada normal: cadência e simetria', () {
      final s = walkProfile.createAnalyzer().analyzeAll(
        gaitFrames(cadence: 110),
      );
      expect(s.stats['cadencia_ppm'], closeTo(110, 6));
      expect(s.stats['passos'], greaterThan(14));
      for (final r in s.results) {
        expect(r.passed, isTrue, reason: r.summary);
      }
    });

    test('joelho rígido na caminhada', () {
      final s = walkProfile.createAnalyzer().analyzeAll(
        gaitFrames(cadence: 110, peakKneeFlex: 25),
      );
      expect(sessionCheck(s, 'knee_swing').passed, isFalse);
    });

    test('corrida com passada longa: overstriding', () {
      final s = runProfile.createAnalyzer().analyzeAll(
        gaitFrames(cadence: 165, thighAmpDeg: 30, peakKneeFlex: 90),
      );
      expect(s.stats['cadencia_ppm'], closeTo(165, 10));
      expect(sessionCheck(s, 'overstride').passed, isFalse);
    });
  });

  group('calibração pelo personal', () {
    RepFeatures elbowAt(double turn) => RepFeatures(
      start: const {'elbow': 170},
      turn: {'elbow': turn},
      end: const {'elbow': 170},
      ranges: const {},
      awaySeconds: 1,
      backSeconds: 1,
    );

    test('sugere um limite que separa as reps marcadas', () {
      final reps = [
        for (final v in <double>[70, 80, 95, 98, 99])
          LabeledRep('push_up', elbowAt(v), const RepLabel.correct()),
        for (final v in <double>[105, 110, 115, 120, 125])
          LabeledRep(
            'push_up',
            elbowAt(v),
            const RepLabel(RepVerdict.incorrect, errors: ['depth']),
          ),
      ];
      final s = ThresholdCalibrator.suggest(
        pushUpProfile,
        reps,
      ).firstWhere((c) => c.checkId == 'depth');
      expect(s.current, 90);
      expect(s.suggested, inInclusiveRange(99, 105));
      expect(s.improves, isTrue);

      final tuned = pushUpProfile.withThresholds({'depth': s.suggested});
      final depth = tuned.checks.firstWhere((c) => c.id == 'depth');
      expect(depth.threshold, s.suggested);
    });

    test('poucos exemplos: sem sugestão', () {
      final reps = [
        LabeledRep('push_up', elbowAt(80), const RepLabel.correct()),
      ];
      expect(ThresholdCalibrator.suggest(pushUpProfile, reps), isEmpty);
    });

    test('marcação e números vão e voltam em JSON', () {
      const l = RepLabel(RepVerdict.incorrect, errors: ['hips'], note: 'x');
      final back = RepLabel.fromJson(l.toJson());
      expect(back.errors, ['hips']);
      final s = pushUpProfile.createAnalyzer().analyzeAll(
        pushUpFrames(angleCurve(reps: 1, top: 172, bottom: 70)),
      );
      final f = RepFeatures.of(s.reps.single);
      final f2 = RepFeatures.fromJson(f.toJson());
      expect(f2.turn['elbow'], f.turn['elbow']);
      expect(f2.ranges['elbow']!.$1, f.ranges['elbow']!.$1);
    });
  });

  test('k-NN reconhece topo e fundo, inclusive espelhado', () {
    final top = pushUpFrames(List.filled(5, 170.0)).map(bothSides);
    final bottom = pushUpFrames(List.filled(5, 70.0)).map(bothSides);
    final knn = PoseKnnClassifier([
      for (final f in top) PoseSample('top', PoseEmbedding.of(f)!),
      for (final f in bottom) PoseSample('bottom', PoseEmbedding.of(f)!),
    ], k: 5);
    final probe = bothSides(pushUpFrames([78]).single);
    expect(knn.best(probe), 'bottom');

    final mirrored = probe.copyWith(
      landmarks: {
        for (final e in probe.landmarks.entries)
          e.key: Landmark(1080 - e.value.x, e.value.y),
      },
    );
    expect(knn.best(mirrored), 'bottom');
  });
}

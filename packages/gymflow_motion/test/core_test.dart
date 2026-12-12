import 'package:flutter_test/flutter_test.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

void main() {
  group('geometria', () {
    test('ângulo reto e raso', () {
      expect(
        angleAt(const Vec2(0, -1), Vec2.zero, const Vec2(1, 0)),
        closeTo(90, 1e-9),
      );
      expect(
        angleAt(const Vec2(-1, 0), Vec2.zero, const Vec2(1, 0)),
        closeTo(180, 1e-9),
      );
    });

    test('inclinação em relação à vertical', () {
      expect(angleFromVertical(const Vec2(0, 10), Vec2.zero), closeTo(0, 1e-9));
      expect(
        angleFromVertical(Vec2.zero, const Vec2(10, 0)),
        closeTo(90, 1e-9),
      );
    });

    test('desvio com sinal: abaixo da reta é positivo', () {
      const a = Vec2(0, 0), b = Vec2(100, 0);
      expect(signedOffsetFromLine(const Vec2(50, 10), a, b), closeTo(10, 1e-9));
      expect(signedOffsetFromLine(const Vec2(50, -7), a, b), closeTo(-7, 1e-9));
    });
  });

  test('filtro 1€ remove tremedeira de um ponto parado', () {
    final f = OneEuroFilter();
    var maxDev = 0.0;
    for (var i = 0; i < 120; i++) {
      final noisy = 0.5 + (i.isEven ? 0.01 : -0.01);
      final out = f.filter(noisy, Duration(milliseconds: 33 * i));
      if (i > 30 && (out - 0.5).abs() > maxDev) maxDev = (out - 0.5).abs();
    }
    expect(maxDev, lessThan(0.005));
  });

  test('escala: tronco de 200 px para 1,70 m', () {
    final s = BodyScale.fromHeight(170)
      ..observe(const Vec2(0, 0), const Vec2(0, 200));
    expect(s.toCm(200), closeTo(48.96, 0.01));
  });

  group('contador de reps', () {
    List<MotionSample> series(List<double> v) => [
      for (var i = 0; i < v.length; i++)
        MotionSample(Duration(milliseconds: 33 * i), {'a': v[i]}),
    ];

    RepCounter counter() =>
        RepCounter(const RepSignalConfig(startThreshold: 150), signalKey: 'a');

    test('conta descida + subida e espera o travamento', () {
      final c = counter();
      final values = <double>[
        170.0,
        170,
        160,
        140,
        110,
        90,
        80,
        85,
        100,
        130,
        150,
        160,
        168,
        ...List.filled(15, 170.0),
      ];
      final reps = series(values).map(c.add).whereType<RepData>().toList();
      expect(reps, hasLength(1));
      expect(reps.single.turn['a'], 80);
      expect(reps.single.last['a'], 170, reason: 'mede o travamento final');
    });

    test('ignora oscilação pequena no topo', () {
      final c = counter();
      final values = <double>[
        170.0,
        145,
        140,
        148,
        155,
        170,
        ...List.filled(15, 170.0),
      ];
      expect(series(values).map(c.add).whereType<RepData>(), isEmpty);
    });

    test('flush fecha a última rep no fim do vídeo', () {
      final c = counter();
      for (final s in series([170.0, 140, 90, 120, 155])) {
        c.add(s);
      }
      expect(c.flush(), isNotNull);
    });
  });

  group('catálogo', () {
    final cat = MovementCatalog.standard;
    test('mapa explícito e heurística', () {
      expect(cat.resolve('Pushups')?.id, 'push_up');
      expect(cat.resolve('Goblet_Squat')?.id, 'squat');
      expect(cat.resolve('Push-Ups_With_Feet_Elevated')?.id, 'push_up');
      expect(cat.resolve('Hack_Squat'), isNull);
      expect(cat.resolve('Single-Arm_Push-Up'), isNull);
      expect(cat.resolve('Barbell_Curl')?.id, 'curl');
      expect(cat.resolve('Cable_Crossover'), isNull);
    });
  });

  test('PoseFrame ida e volta em JSON', () {
    final f = PoseFrame(
      timestamp: const Duration(milliseconds: 40),
      imageWidth: 720,
      imageHeight: 1280,
      landmarks: {BodyLandmark.leftKnee: const Landmark(1, 2, likelihood: 0.7)},
    );
    final back = PoseFrame.fromJson(f.toJson());
    expect(back.timestamp, f.timestamp);
    expect(back[BodyLandmark.leftKnee]!.likelihood, 0.7);
  });
}

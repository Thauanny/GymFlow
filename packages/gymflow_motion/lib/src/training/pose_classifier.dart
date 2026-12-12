import 'dart:math' as math;

import '../pose/body_landmark.dart';
import '../pose/pose_frame.dart';

/// Vetor de uma pose normalizado: centro no quadril, escala pelo tronco,
/// independente de posição e distância da câmera (mesma ideia da
/// classificação de poses do ML Kit).
abstract final class PoseEmbedding {
  static const _points = [
    BodyLandmark.nose,
    BodyLandmark.leftShoulder,
    BodyLandmark.rightShoulder,
    BodyLandmark.leftElbow,
    BodyLandmark.rightElbow,
    BodyLandmark.leftWrist,
    BodyLandmark.rightWrist,
    BodyLandmark.leftHip,
    BodyLandmark.rightHip,
    BodyLandmark.leftKnee,
    BodyLandmark.rightKnee,
    BodyLandmark.leftAnkle,
    BodyLandmark.rightAnkle,
  ];

  static List<double>? of(PoseFrame f, {bool mirror = false}) {
    final lh = f[BodyLandmark.leftHip], rh = f[BodyLandmark.rightHip];
    final ls = f[BodyLandmark.leftShoulder], rs = f[BodyLandmark.rightShoulder];
    if (lh == null || rh == null || ls == null || rs == null) return null;
    final cx = (lh.x + rh.x) / 2, cy = (lh.y + rh.y) / 2;
    final sx = (ls.x + rs.x) / 2, sy = (ls.y + rs.y) / 2;
    final torso = math.sqrt((sx - cx) * (sx - cx) + (sy - cy) * (sy - cy));
    if (torso == 0) return null;
    final out = <double>[];
    for (final p in _points) {
      final l = f[p];
      if (l == null) return null;
      final x = (l.x - cx) / torso;
      out
        ..add(mirror ? -x : x)
        ..add((l.y - cy) / torso);
    }
    return out;
  }
}

/// Uma pose de exemplo com o rótulo (ex.: "push_up:start", "squat:turn",
/// ou "squat:erro_profundidade").
class PoseSample {
  final String label;
  final List<double> vector;
  const PoseSample(this.label, this.vector);

  Map<String, Object> toJson() => {'l': label, 'v': vector};

  factory PoseSample.fromJson(Map<String, dynamic> j) => PoseSample(
    j['l'] as String,
    [for (final v in j['v'] as List) (v as num).toDouble()],
  );
}

/// Classificador k-NN de poses. Compara também com a pose espelhada,
/// para funcionar com a pessoa virada para qualquer lado.
class PoseKnnClassifier {
  final List<PoseSample> samples;
  final int k;

  const PoseKnnClassifier(this.samples, {this.k = 10});

  /// Fração dos k vizinhos de cada rótulo (vazio se não há exemplos).
  Map<String, double> classify(PoseFrame f) {
    final v = PoseEmbedding.of(f), m = PoseEmbedding.of(f, mirror: true);
    if (v == null || m == null || samples.isEmpty) return const {};
    final scored = [
      for (final s in samples)
        (s.label, math.min(_dist(v, s.vector), _dist(m, s.vector))),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final top = scored.take(k).toList();
    final out = <String, double>{};
    for (final (label, _) in top) {
      out[label] = (out[label] ?? 0) + 1 / top.length;
    }
    return out;
  }

  /// Rótulo mais votado (null se não há exemplos).
  String? best(PoseFrame f) {
    final c = classify(f);
    if (c.isEmpty) return null;
    return c.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  static double _dist(List<double> a, List<double> b) {
    var s = 0.0;
    for (var i = 0; i < a.length && i < b.length; i++) {
      final d = a[i] - b[i];
      s += d * d;
    }
    return s;
  }
}

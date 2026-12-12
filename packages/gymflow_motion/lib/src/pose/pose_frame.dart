import '../math/vec2.dart';
import 'body_landmark.dart';

/// Um ponto detectado, em pixels da imagem já rotacionada (em pé).
class Landmark {
  final double x, y, z;

  /// Probabilidade (0–1) de o ponto estar no quadro.
  final double likelihood;

  const Landmark(this.x, this.y, {this.z = 0, this.likelihood = 1});

  Vec2 get xy => Vec2(x, y);

  Map<String, Object> toJson() => {'x': x, 'y': y, 'z': z, 'p': likelihood};

  factory Landmark.fromJson(Map<String, dynamic> j) => Landmark(
    (j['x'] as num).toDouble(),
    (j['y'] as num).toDouble(),
    z: (j['z'] as num? ?? 0).toDouble(),
    likelihood: (j['p'] as num? ?? 1).toDouble(),
  );
}

/// Pose de um quadro. Independente do detector: o adaptador (ML Kit etc.)
/// converte a saída dele para este formato.
class PoseFrame {
  final Duration timestamp;
  final double imageWidth, imageHeight;
  final Map<BodyLandmark, Landmark> landmarks;

  const PoseFrame({
    required this.timestamp,
    required this.imageWidth,
    required this.imageHeight,
    required this.landmarks,
  });

  Landmark? operator [](BodyLandmark l) => landmarks[l];

  double likelihoodOf(BodyLandmark l) => landmarks[l]?.likelihood ?? 0;

  PoseFrame copyWith({
    Duration? timestamp,
    Map<BodyLandmark, Landmark>? landmarks,
  }) => PoseFrame(
    timestamp: timestamp ?? this.timestamp,
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    landmarks: landmarks ?? this.landmarks,
  );

  Map<String, Object> toJson() => {
    't': timestamp.inMicroseconds,
    'w': imageWidth,
    'h': imageHeight,
    'l': {for (final e in landmarks.entries) e.key.name: e.value.toJson()},
  };

  factory PoseFrame.fromJson(Map<String, dynamic> j) => PoseFrame(
    timestamp: Duration(microseconds: j['t'] as int),
    imageWidth: (j['w'] as num).toDouble(),
    imageHeight: (j['h'] as num).toDouble(),
    landmarks: {
      for (final e in (j['l'] as Map<String, dynamic>).entries)
        BodyLandmark.values.byName(e.key): Landmark.fromJson(
          e.value as Map<String, dynamic>,
        ),
    },
  );
}

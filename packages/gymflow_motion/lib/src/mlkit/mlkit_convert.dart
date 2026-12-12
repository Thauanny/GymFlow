import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../pose/body_landmark.dart';
import '../pose/pose_frame.dart';

/// Converte a pose do ML Kit para o [PoseFrame] da lib. Os 33 pontos têm
/// os mesmos nomes e a mesma ordem (padrão BlazePose).
///
/// [width]/[height] são as dimensões da imagem "em pé" (já rotacionada),
/// no mesmo sistema de coordenadas dos pontos.
PoseFrame poseToFrame(
  Pose pose,
  Duration t, {
  required double width,
  required double height,
}) {
  var w = width, h = height;
  // Segurança: se os pontos claramente usam a outra orientação, troca.
  var maxX = 0.0, maxY = 0.0;
  for (final l in pose.landmarks.values) {
    if (l.likelihood < 0.5) continue;
    if (l.x > maxX) maxX = l.x;
    if (l.y > maxY) maxY = l.y;
  }
  if (maxX > w * 1.1 && maxX <= h * 1.05 && maxY <= w * 1.05) {
    (w, h) = (h, w);
  }
  return PoseFrame(
    timestamp: t,
    imageWidth: w,
    imageHeight: h,
    landmarks: {
      for (final e in pose.landmarks.entries)
        BodyLandmark.values.byName(e.key.name): Landmark(
          e.value.x,
          e.value.y,
          z: e.value.z,
          likelihood: e.value.likelihood,
        ),
    },
  );
}

/// Pessoa principal quando o ML Kit devolve mais de uma: a de maior
/// confiança média.
Pose? mainPose(List<Pose> poses) {
  if (poses.isEmpty) return null;
  double score(Pose p) => p.landmarks.isEmpty
      ? 0
      : p.landmarks.values.fold<double>(0, (a, l) => a + l.likelihood) /
            p.landmarks.length;
  return poses.reduce((a, b) => score(a) >= score(b) ? a : b);
}

/// Os 33 pontos do corpo no padrão BlazePose (mesma ordem do ML Kit
/// `PoseLandmarkType` e do MediaPipe Pose Landmarker).
enum BodyLandmark {
  nose,
  leftEyeInner,
  leftEye,
  leftEyeOuter,
  rightEyeInner,
  rightEye,
  rightEyeOuter,
  leftEar,
  rightEar,
  leftMouth,
  rightMouth,
  leftShoulder,
  rightShoulder,
  leftElbow,
  rightElbow,
  leftWrist,
  rightWrist,
  leftPinky,
  rightPinky,
  leftIndex,
  rightIndex,
  leftThumb,
  rightThumb,
  leftHip,
  rightHip,
  leftKnee,
  rightKnee,
  leftAnkle,
  rightAnkle,
  leftHeel,
  rightHeel,
  leftFootIndex,
  rightFootIndex,
}

enum BodySide { left, right }

/// Articulação sem lado; o lado é resolvido pelo [BodySide] escolhido
/// (o mais visível para a câmera).
enum BodyJoint {
  ear(BodyLandmark.leftEar, BodyLandmark.rightEar),
  shoulder(BodyLandmark.leftShoulder, BodyLandmark.rightShoulder),
  elbow(BodyLandmark.leftElbow, BodyLandmark.rightElbow),
  wrist(BodyLandmark.leftWrist, BodyLandmark.rightWrist),
  hip(BodyLandmark.leftHip, BodyLandmark.rightHip),
  knee(BodyLandmark.leftKnee, BodyLandmark.rightKnee),
  ankle(BodyLandmark.leftAnkle, BodyLandmark.rightAnkle),
  heel(BodyLandmark.leftHeel, BodyLandmark.rightHeel),
  footIndex(BodyLandmark.leftFootIndex, BodyLandmark.rightFootIndex);

  final BodyLandmark left, right;
  const BodyJoint(this.left, this.right);

  BodyLandmark on(BodySide side) => side == BodySide.left ? left : right;
}

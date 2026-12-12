/// Detector de pose do Google ML Kit (Android/iOS): câmera ao vivo e
/// análise de vídeo gravado. Usa `dart:io`: importe só no app mobile
/// (via import condicional), nunca no build web.
library;

export 'src/mlkit/camera_pose_source.dart';
export 'src/mlkit/frame_clip.dart';
export 'src/mlkit/mlkit_convert.dart';
export 'src/mlkit/pose_frame_files.dart';
export 'src/mlkit/video_pose_extractor.dart';

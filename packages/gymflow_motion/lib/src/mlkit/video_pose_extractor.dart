import 'dart:io';
import 'dart:ui' as ui;

import 'package:get_thumbnail_video/index.dart';
import 'package:get_thumbnail_video/video_thumbnail.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../pose/pose_frame.dart';
import 'mlkit_convert.dart';

/// Progresso da extração (0–1).
typedef ExtractProgress = void Function(double progress);

/// Analisa um vídeo gravado: extrai quadros a [fps] por segundo, roda o
/// ML Kit (modelo "accurate") em cada um e devolve os [PoseFrame].
///
/// Mais preciso que o ao vivo (modelo maior, sem pressa), porém mais
/// lento: ~0,1–0,3 s por quadro, dependendo do aparelho.
class VideoPoseExtractor {
  final double fps;

  /// Altura máxima dos quadros extraídos (menor = mais rápido).
  final int maxHeight;

  bool _cancelled = false;

  VideoPoseExtractor({this.fps = 10, this.maxHeight = 720});

  void cancel() => _cancelled = true;

  /// Duração do vídeo.
  static Future<Duration> durationOf(String path) async {
    final c = VideoPlayerController.file(File(path));
    try {
      await c.initialize();
      return c.value.duration;
    } finally {
      await c.dispose();
    }
  }

  Future<List<PoseFrame>> extract(
    String videoPath, {
    ExtractProgress? onProgress,
    Duration? maxDuration,
  }) async {
    _cancelled = false;
    var duration = await durationOf(videoPath);
    if (maxDuration != null && duration > maxDuration) duration = maxDuration;
    final stepMs = (1000 / fps).round();
    final total = (duration.inMilliseconds / stepMs).floor();
    final tmp = await getTemporaryDirectory();
    final detector = PoseDetector(
      options: PoseDetectorOptions(
        model: PoseDetectionModel.accurate,
        mode: PoseDetectionMode.stream,
      ),
    );
    final out = <PoseFrame>[];
    try {
      for (var i = 0; i <= total && !_cancelled; i++) {
        final ms = i * stepMs;
        final file = await VideoThumbnail.thumbnailFile(
          video: videoPath,
          thumbnailPath: '${tmp.path}/gf_pose_$i.jpg',
          imageFormat: ImageFormat.JPEG,
          maxHeight: maxHeight,
          timeMs: ms,
          quality: 85,
        );
        try {
          final (w, h) = await _imageSize(file.path);
          final pose = mainPose(
            await detector.processImage(InputImage.fromFilePath(file.path)),
          );
          if (pose != null) {
            out.add(
              poseToFrame(
                pose,
                Duration(milliseconds: ms),
                width: w,
                height: h,
              ),
            );
          }
        } finally {
          try {
            await File(file.path).delete();
          } catch (_) {}
        }
        onProgress?.call(total == 0 ? 1 : i / total);
      }
    } finally {
      await detector.close();
    }
    return out;
  }

  /// Dimensões do JPEG sem decodificar a imagem inteira.
  static Future<(double, double)> _imageSize(String path) async {
    final bytes = await File(path).readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    final size = (desc.width.toDouble(), desc.height.toDouble());
    desc.dispose();
    buffer.dispose();
    return size;
  }
}

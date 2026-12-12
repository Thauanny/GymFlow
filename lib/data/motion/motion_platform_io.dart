import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';
import 'package:gymflow_motion/gymflow_motion.dart';
import 'package:path_provider/path_provider.dart';
import 'package:gymflow_motion/mlkit.dart';

import '../../state/motion/motion_ports.dart';

/// Implementações das portas da análise com câmera + ML Kit.
/// Só Android/iOS: importar apenas a partir de `motion_entry_io.dart`.

class FileFrameStore implements MotionFrameStore {
  const FileFrameStore();
  @override
  Future<String> save(String id, List<PoseFrame> frames) =>
      PoseFrameFiles.save(id, frames);
  @override
  Future<List<PoseFrame>?> load(String name) => PoseFrameFiles.load(name);
  @override
  Future<void> delete(String name) => PoseFrameFiles.delete(name);
}

class CameraLiveSource implements LivePoseSource {
  /// Resolução baixa: o modelo trabalha numa imagem pequena de qualquer
  /// jeito, e a alta custava 10× mais por quadro (medido: 30–50 ms contra
  /// 300+ ms). Para comparar: `--dart-define=MOTION_RES=medium`.
  static const _res = String.fromEnvironment('MOTION_RES');

  /// Grava o vídeo da série. Nos emuladores gravar + analisar ao mesmo
  /// tempo gira a imagem e deixa a detecção 5× mais lenta (codificação sem
  /// hardware): para testar neles, `--dart-define=MOTION_RECORD=false`.
  static const records = bool.fromEnvironment(
    'MOTION_RECORD',
    defaultValue: true,
  );

  final _camera = CameraPoseSource(
    resolution: switch (_res) {
      'medium' => ResolutionPreset.medium,
      'high' => ResolutionPreset.high,
      _ => ResolutionPreset.low,
    },
    record: records,
  );

  /// Para o preview da câmera na tela.
  CameraController? get controller => _camera.controller;

  @override
  Stream<PoseFrame> get frames => _camera.frames;
  @override
  bool get mirrored => _camera.mirrored;
  @override
  Future<void> get ready => _camera.ready;

  @override
  Future<void> start({required bool front}) async {
    try {
      await _camera.start(front: front);
    } on CameraException catch (e) {
      throw MotionSourceError(
        e.code == 'CameraAccessDenied'
            ? 'Permita o acesso à câmera nas configurações do aparelho.'
            : 'Não foi possível abrir a câmera (${e.code}).',
      );
    } on StateError catch (e) {
      throw MotionSourceError(e.message);
    }
  }

  @override
  Future<String?> stopRecording() => _camera.stopRecording();

  @override
  Future<void> dispose() => _camera.dispose();
}

/// Vídeos das séries: pasta `motion_videos` do app + álbum na galeria.
class FileVideoStore implements MotionVideoStore {
  const FileVideoStore();

  static Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/motion_videos').create(recursive: true);
  }

  @override
  Future<String?> keep(String tempPath, String id) async {
    final src = File(tempPath);
    if (!src.existsSync()) return null;
    final ext = tempPath.contains('.') ? tempPath.split('.').last : 'mp4';
    final dest = '${(await _dir()).path}/$id.$ext';
    try {
      return (await src.rename(dest)).path;
    } on FileSystemException {
      // pastas em volumes diferentes: copia e apaga
      final copy = await src.copy(dest);
      await src.delete();
      return copy.path;
    } finally {
      // o replay leve nasce numa pasta temporária só dele
      if (FrameClip.isClip(tempPath)) {
        try {
          await src.parent.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  @override
  Future<bool> toGallery(String path) async {
    // o replay leve (miniaturas) é só do app: não é vídeo
    if (FrameClip.isClip(path)) return false;
    try {
      if (!await Gal.hasAccess(toAlbum: true) &&
          !await Gal.requestAccess(toAlbum: true)) {
        return false;
      }
      await Gal.putVideo(path, album: MotionVideoStore.album);
      return true;
    } catch (e) {
      debugPrint('galeria: $e');
      return false;
    }
  }

  @override
  Future<void> delete(String path) async {
    final f = File(path);
    if (f.existsSync()) await f.delete();
  }
}

class MlkitVideoReader implements VideoPoseReader {
  final _extractor = VideoPoseExtractor();

  @override
  Future<List<PoseFrame>> extract(
    String path, {
    void Function(double progress)? onProgress,
    Duration? maxDuration,
  }) => _extractor.extract(
    path,
    onProgress: onProgress,
    maxDuration: maxDuration,
  );

  @override
  void cancel() => _extractor.cancel();
}

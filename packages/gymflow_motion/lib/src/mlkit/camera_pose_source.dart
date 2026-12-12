import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../pose/pose_frame.dart';
import 'frame_clip.dart';
import 'mlkit_convert.dart';

/// Detector ao vivo compartilhado. A primeira detecção carrega o modelo e
/// pode levar segundos; com [warmUp] isso acontece antes da câmera abrir,
/// e as séries seguintes já encontram o modelo pronto.
abstract final class LivePoseDetector {
  static PoseDetector? _detector;
  static Future<void>? _warm;

  static PoseDetector get instance => _detector ??= PoseDetector(
    options: PoseDetectorOptions(
      model: PoseDetectionModel.base,
      mode: PoseDetectionMode.stream,
    ),
  );

  /// Carrega o modelo com uma imagem vazia (só a primeira chamada faz algo).
  static Future<void> warmUp() => _warm ??= () async {
    const w = 64, h = 64;
    final android = Platform.isAndroid;
    try {
      await instance.processImage(
        InputImage.fromBytes(
          bytes: Uint8List(android ? w * h * 3 ~/ 2 : w * h * 4),
          metadata: InputImageMetadata(
            size: const Size(64, 64),
            rotation: InputImageRotation.rotation0deg,
            format: android ? InputImageFormat.nv21 : InputImageFormat.bgra8888,
            bytesPerRow: android ? w : w * 4,
          ),
        ),
      );
    } catch (e) {
      debugPrint('pose warm-up: $e');
    }
  }();

  /// Libera o modelo (ex.: ao sair da análise de movimento).
  static Future<void> release() async {
    final d = _detector;
    _detector = null;
    _warm = null;
    await d?.close();
  }
}

/// Câmera + ML Kit ao vivo: abre a câmera, manda os quadros para o
/// detector (descartando os que chegam enquanto o anterior ainda está
/// sendo processado) e publica um [PoseFrame] por quadro detectado.
class CameraPoseSource {
  final ResolutionPreset resolution;

  /// Grava o vídeo da série junto com a detecção (os tempos das poses
  /// começam no início do vídeo, para sincronizar na revisão).
  final bool record;
  bool _recording = false;

  /// Sem vídeo, guarda um replay leve (miniaturas) para a revisão.
  final bool clip;
  FrameClipWriter? _clip;
  final _frames = StreamController<PoseFrame>.broadcast();

  CameraController? _controller;
  CameraDescription? _camera;
  bool _busy = false;
  final _clock = Stopwatch();

  /// Liga o log de desempenho: `--dart-define=MOTION_STATS=true`.
  static const _logStats = bool.fromEnvironment('MOTION_STATS');
  int _seen = 0, _done = 0, _found = 0;
  Duration _spent = Duration.zero, _lastLog = Duration.zero;

  CameraPoseSource({
    this.resolution = ResolutionPreset.medium,
    this.record = false,
    this.clip = true,
  });

  /// Está gravando vídeo de fato (alguns aparelhos/emuladores não
  /// conseguem gravar e analisar ao mesmo tempo: aí só analisa).
  bool get recording => _recording;

  /// Completa quando o detector já carregou o modelo.
  Future<void> get ready => LivePoseDetector.warmUp();

  Stream<PoseFrame> get frames => _frames.stream;
  CameraController? get controller => _controller;

  /// A prévia da câmera frontal é espelhada: o desenho também deve ser.
  bool get mirrored => _camera?.lensDirection == CameraLensDirection.front;

  /// Abre a câmera ([front] = frontal) e começa a detectar.
  Future<void> start({bool front = false}) async {
    unawaited(LivePoseDetector.warmUp());
    await _stopCamera();
    final cams = await availableCameras();
    if (cams.isEmpty) throw StateError('Nenhuma câmera disponível.');
    final want = front ? CameraLensDirection.front : CameraLensDirection.back;
    final cam = cams.firstWhere(
      (c) => c.lensDirection == want,
      orElse: () => cams.first,
    );
    final c = CameraController(
      cam,
      resolution,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    await c.initialize();
    // a tela é travada em retrato: a gravação (e a prévia durante ela)
    // também, senão o plugin usa a orientação do sensor e a imagem gira
    try {
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } catch (_) {}
    _camera = cam;
    _controller = c;
    _recording = false;
    if (record) {
      try {
        _clock
          ..reset()
          ..start();
        await c.startVideoRecording(onAvailable: _onImage);
        _recording = true;
        return;
      } catch (e) {
        debugPrint('pose: sem gravação de vídeo ($e)');
      }
    }
    if (clip) {
      try {
        _clip = await FrameClipWriter.create(mirrored: mirrored);
      } catch (e) {
        debugPrint('pose: sem replay leve ($e)');
      }
    }
    _clock
      ..reset()
      ..start();
    await c.startImageStream(_onImage);
  }

  /// Para a gravação e devolve o arquivo do vídeo, ou do replay leve
  /// (`.gfclip`, ver [FrameClip]); null se não gravou nada.
  Future<String?> stopRecording() async {
    final clip = _clip;
    if (clip != null) {
      _clip = null;
      return clip.close();
    }
    final c = _controller;
    if (c == null || !_recording || !c.value.isRecordingVideo) return null;
    _recording = false;
    try {
      final file = await c.stopVideoRecording();
      return file.path;
    } catch (e) {
      debugPrint('pose: falha ao salvar o vídeo ($e)');
      return null;
    }
  }

  Future<void> _onImage(CameraImage image) async {
    if (_logStats) _stats();
    _seen++;
    if (_controller != null) {
      try {
        _clip?.add(image, _clock.elapsed, _rotation());
      } catch (e) {
        debugPrint('clip: $e');
        _clip = null;
      }
    }
    if (_busy || _frames.isClosed) return;
    final input = _toInputImage(image);
    if (input == null) {
      if (_logStats && _seen % 30 == 1) {
        debugPrint(
          'motion: quadro recusado formato=${image.format.raw} '
          '(${image.format.group}) planos=${image.planes.length} '
          'rot=${_rotation()} ${image.width}x${image.height}',
        );
      }
      return;
    }
    _busy = true;
    final t = _clock.elapsed;
    try {
      final pose = mainPose(
        await LivePoseDetector.instance.processImage(input),
      );
      _done++;
      _spent += _clock.elapsed - t;
      if (pose != null) _found++;
      if (!_frames.isClosed) {
        final (w, h) = _uprightSize(image);
        // sem pessoa, manda um quadro vazio: senão o último esqueleto
        // (e o aviso dele) fica congelado na tela
        _frames.add(
          pose == null
              ? PoseFrame(
                  timestamp: t,
                  imageWidth: w,
                  imageHeight: h,
                  landmarks: const {},
                )
              : poseToFrame(pose, t, width: w, height: h),
        );
      }
    } catch (e) {
      debugPrint('pose: $e');
    } finally {
      _busy = false;
    }
  }

  void _stats() {
    final now = _clock.elapsed;
    final dt = now - _lastLog;
    if (dt < const Duration(seconds: 2)) return;
    final secs = dt.inMicroseconds / 1e6;
    debugPrint(
      'motion: câmera ${(_seen / secs).toStringAsFixed(1)} q/s, '
      'detecção ${(_done / secs).toStringAsFixed(1)} q/s '
      '(${_done == 0 ? '-' : (_spent.inMilliseconds / _done).round()} ms), '
      'pessoa em $_found/$_done',
    );
    _seen = _done = _found = 0;
    _spent = Duration.zero;
    _lastLog = now;
  }

  static const _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  int _rotation() {
    final cam = _camera!, c = _controller!;
    if (Platform.isIOS) return cam.sensorOrientation;
    final comp =
        _orientations[c.value.lockedCaptureOrientation ??
            c.value.deviceOrientation] ??
        0;
    return cam.lensDirection == CameraLensDirection.front
        ? (cam.sensorOrientation + comp) % 360
        : (cam.sensorOrientation - comp + 360) % 360;
  }

  /// No Android os pontos vêm na imagem já rotacionada (largura e altura
  /// trocam em 90°/270°); no iOS os quadros já chegam em pé.
  (double, double) _uprightSize(CameraImage img) {
    final w = img.width.toDouble(), h = img.height.toDouble();
    if (Platform.isAndroid && _rotation() % 180 != 0) return (h, w);
    return (w, h);
  }

  InputImage? _toInputImage(CameraImage image) {
    final rotation = InputImageRotationValue.fromRawValue(_rotation());
    final format = InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (rotation == null || format == null) return null;
    if (Platform.isAndroid && format != InputImageFormat.nv21) return null;
    if (Platform.isIOS && format != InputImageFormat.bgra8888) return null;
    if (image.planes.length != 1) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _stopCamera() async {
    final clip = _clip;
    _clip = null;
    await clip?.discard(); // série descartada
    final c = _controller;
    _controller = null;
    if (c == null) return;
    if (c.value.isRecordingVideo) {
      try {
        final f = await c.stopVideoRecording();
        await File(f.path).delete(); // série descartada
      } catch (_) {}
    }
    if (c.value.isStreamingImages) await c.stopImageStream();
    _recording = false;
    await c.dispose();
  }

  Future<void> dispose() async {
    await _stopCamera();
    await _frames.close();
  }
}

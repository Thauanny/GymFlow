import 'package:gymflow_motion/gymflow_motion.dart';

/// O que os cubits da análise de movimento precisam do aparelho. As
/// implementações com câmera/ML Kit ficam em
/// `data/motion/motion_platform_io.dart` (só Android/iOS); nos testes
/// entram versões em memória.

/// Quadros de pose salvos em arquivo (para rever uma sessão).
abstract interface class MotionFrameStore {
  /// Salva e devolve o nome do arquivo (guardado na sessão).
  Future<String> save(String id, List<PoseFrame> frames);
  Future<List<PoseFrame>?> load(String name);
  Future<void> delete(String name);
}

/// Erro de câmera/vídeo já em texto para o aluno.
class MotionSourceError implements Exception {
  final String message;
  const MotionSourceError(this.message);
  @override
  String toString() => message;
}

/// Fonte de poses ao vivo (câmera + detector).
abstract interface class LivePoseSource {
  /// Abre a câmera; lança [MotionSourceError] se não conseguir.
  Future<void> start({required bool front});
  Stream<PoseFrame> get frames;

  /// A imagem vem espelhada (câmera frontal)?
  bool get mirrored;

  /// Completa quando o detector carregou o modelo (a primeira detecção
  /// pode levar alguns segundos).
  Future<void> get ready;

  /// Para a gravação do vídeo da série e devolve o arquivo temporário
  /// (null se o aparelho não conseguiu gravar).
  Future<String?> stopRecording();
  Future<void> dispose();
}

/// Vídeos das séries ao vivo: uma cópia na pasta do app (para rever com o
/// esqueleto) e outra na galeria, no álbum do app.
abstract interface class MotionVideoStore {
  /// Nome do álbum na galeria.
  static const album = 'GymFlow';

  /// Move o vídeo temporário para a pasta do app; devolve o caminho final.
  Future<String?> keep(String tempPath, String id);

  /// Copia para a galeria (álbum [album]); false se não deu (permissão).
  Future<bool> toGallery(String path);

  /// Apaga a cópia do app (a da galeria só pela galeria).
  Future<void> delete(String path);
}

/// Lê um vídeo gravado e detecta a pose quadro a quadro.
abstract interface class VideoPoseReader {
  Future<List<PoseFrame>> extract(
    String path, {
    void Function(double progress)? onProgress,
    Duration? maxDuration,
  });
  void cancel();
}

/// Análise do personal IA: JSON validado, ou null se não deu para analisar.
typedef CoachReview = Future<Map<String, dynamic>?> Function(SessionReport);

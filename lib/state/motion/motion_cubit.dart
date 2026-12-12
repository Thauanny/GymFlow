import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../data/motion/motion_store.dart';
import 'motion_ports.dart';

class MotionState {
  /// Da mais recente para a mais antiga.
  final List<MotionSession> sessions;
  final double heightCm;

  /// Limites ajustados pelo personal: perfil → verificação → valor.
  final Map<String, Map<String, double>> thresholds;

  /// Reps marcadas pelo personal (base da calibração).
  final List<LabeledRep> labeled;

  const MotionState({
    this.sessions = const [],
    this.heightCm = 170,
    this.thresholds = const {},
    this.labeled = const [],
  });
}

/// Histórico, altura do aluno e calibração da análise de movimento.
/// Vale enquanto a análise está aberta (ver `openMotion`); os dados
/// ficam no [MotionStore].
class MotionCubit extends Cubit<MotionState> {
  static const minHeightCm = 100.0, maxHeightCm = 230.0;

  final MotionStore _store;
  final MotionFrameStore _frames;
  final MotionVideoStore? _videos;

  MotionCubit(this._store, this._frames, {MotionVideoStore? videos})
    : _videos = videos,
      super(_read(_store));

  static MotionState _read(MotionStore s) => MotionState(
    sessions: s.sessions(),
    heightCm: s.heightCm,
    thresholds: s.thresholds(),
    labeled: s.labeledReps(),
  );

  void _sync() {
    if (!isClosed) emit(_read(_store));
  }

  /// Perfil com os limites ajustados pelo personal.
  MovementProfile tuned(MovementProfile p) => _store.tuned(p);

  /// false (sem salvar) fora de [minHeightCm]..[maxHeightCm].
  Future<bool> setHeight(double cm) async {
    if (cm < minHeightCm || cm > maxHeightCm) return false;
    await _store.setHeightCm(cm);
    _sync();
    return true;
  }

  /// Salva os quadros em arquivo e o resumo da sessão. Sessões antigas
  /// que saem do limite têm os arquivos apagados.
  Future<MotionSession> record({
    required SessionReport report,
    required List<PoseFrame> frames,
    required MotionSource source,
    String? exerciseId,
    String? videoPath,

    /// Vídeo recém-gravado (temporário): vai para a pasta do app e uma
    /// cópia para a galeria.
    String? recordedVideo,
  }) async {
    final id = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final file = await _frames.save(id, frames);
    var inGallery = false;
    final videos = _videos;
    if (recordedVideo != null && videos != null) {
      videoPath = await videos.keep(recordedVideo, id);
      if (videoPath != null) inGallery = await videos.toGallery(videoPath);
    }
    final session = MotionSession.fromReport(
      report,
      id: id,
      source: source,
      exerciseId: exerciseId,
      framesFile: file,
      videoPath: videoPath,
      inGallery: inGallery,
    );
    final dropped = await _store.save(session);
    for (final s in dropped) {
      if (s.framesFile != null) await _frames.delete(s.framesFile!);
      await _deleteOwnVideo(s);
    }
    _sync();
    return session;
  }

  /// Regrava uma sessão alterada (marcações, análise do personal IA).
  Future<void> update(MotionSession s) async {
    await _store.save(s);
    _sync();
  }

  Future<void> delete(MotionSession s) async {
    await _store.delete(s.id);
    if (s.framesFile != null) await _frames.delete(s.framesFile!);
    await _deleteOwnVideo(s);
    _sync();
  }

  /// Apaga o vídeo gravado pelo app (a cópia da galeria fica com o aluno).
  /// A sessão continua, revisável só pelo esqueleto.
  Future<MotionSession> deleteVideo(MotionSession s) async {
    await _deleteOwnVideo(s);
    final updated = s.copyWith(clearVideo: true);
    await _store.save(updated);
    _sync();
    return updated;
  }

  /// Só apaga vídeos de sessões ao vivo: os de análise de vídeo são do
  /// próprio aluno (escolhidos da galeria).
  Future<void> _deleteOwnVideo(MotionSession s) async {
    final path = s.videoPath, videos = _videos;
    if (path == null || videos == null || s.source != MotionSource.live) {
      return;
    }
    await videos.delete(path);
  }

  /// Quadros da sessão, ou null se não estão neste aparelho.
  Future<List<PoseFrame>?> framesOf(MotionSession s) async {
    final name = s.framesFile;
    return name == null ? null : _frames.load(name);
  }

  List<CalibrationSuggestion> suggestionsFor(RepProfile p) =>
      ThresholdCalibrator.suggest(tuned(p) as RepProfile, state.labeled);

  Future<void> applySuggestion(String profileId, CalibrationSuggestion s) =>
      setThreshold(profileId, s.checkId, s.suggested);

  Future<void> setThreshold(String profileId, String checkId, double v) async {
    await _store.setThreshold(profileId, checkId, v);
    _sync();
  }

  Future<void> resetThresholds(String profileId) async {
    await _store.resetThresholds(profileId);
    _sync();
  }
}

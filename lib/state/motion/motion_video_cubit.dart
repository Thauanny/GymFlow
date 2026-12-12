import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../data/motion/motion_store.dart';
import 'motion_cubit.dart';
import 'motion_ports.dart';

class MotionVideoState {
  final double progress;
  final String? error;

  /// Preenchidos quando a análise terminou e foi salva.
  final MotionSession? session;
  final List<PoseFrame> frames;

  const MotionVideoState({
    this.progress = 0,
    this.error,
    this.session,
    this.frames = const [],
  });

  bool get done => session != null;
}

/// Processa um vídeo gravado: detecta a pose em cada quadro, analisa e
/// salva a sessão.
class MotionVideoCubit extends Cubit<MotionVideoState> {
  static const maxDuration = Duration(minutes: 2);

  final VideoPoseReader _reader;
  final MovementProfile profile;
  final MotionCubit _library;
  final String videoPath;
  final String? exerciseId;

  MotionVideoCubit({
    required VideoPoseReader reader,
    required this.profile,
    required MotionCubit library,
    required this.videoPath,
    this.exerciseId,
  }) : _reader = reader,
       _library = library,
       super(const MotionVideoState());

  void _fail(String message) {
    if (!isClosed) {
      emit(MotionVideoState(progress: state.progress, error: message));
    }
  }

  Future<void> run() async {
    final List<PoseFrame> frames;
    try {
      frames = await _reader.extract(
        videoPath,
        maxDuration: maxDuration,
        onProgress: (p) {
          if (!isClosed) emit(MotionVideoState(progress: p));
        },
      );
    } catch (_) {
      return _fail('Não foi possível ler o vídeo.');
    }
    if (isClosed) return;
    if (frames.length < 10) {
      return _fail(
        'Não encontrei uma pessoa no vídeo. Filme o corpo inteiro, de lado '
        'e com boa luz.',
      );
    }
    final report = profile
        .createAnalyzer(userHeightCm: _library.state.heightCm)
        .analyzeAll(frames);
    if (report.isEmpty) {
      return _fail('Não encontrei repetições completas. ${profile.setupHint}');
    }
    try {
      final session = await _library.record(
        report: report,
        frames: frames,
        source: MotionSource.video,
        exerciseId: exerciseId,
        videoPath: videoPath,
      );
      if (!isClosed) {
        emit(MotionVideoState(progress: 1, session: session, frames: frames));
      }
    } catch (_) {
      _fail('Não foi possível salvar a análise.');
    }
  }

  @override
  Future<void> close() {
    _reader.cancel();
    return super.close();
  }
}

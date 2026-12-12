import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';
import 'package:gymflow_motion/widgets.dart' show CurvePoint;

import '../../data/motion/motion_store.dart';
import 'motion_cubit.dart';
import 'motion_ports.dart';

enum LiveStatus {
  starting,
  running,
  failed,
  finishing,

  /// Sessão salva: abrir o resultado.
  finished,

  /// Curta demais para analisar: só fechar.
  discarded,
}

class MotionLiveState {
  final LiveStatus status;
  final bool front;

  /// O detector já carregou o modelo?
  final bool detectorReady;
  final String? error;
  final MotionSnapshot? snapshot;

  /// Curva do sinal da rep (últimos ~40 s) e o instante de cada rep.
  final List<CurvePoint> curve;
  final List<double> repMarks;

  /// Última rep concluída, mostrada por alguns segundos.
  final RepReport? lastRep;

  /// Molde de posição: enquanto não [armed], só confere o enquadramento.
  final PositionStatus? position;

  /// A pessoa já se posicionou: a análise está contando.
  final bool armed;

  /// Com [LiveStatus.finished].
  final MotionSession? session;
  final List<PoseFrame> frames;

  const MotionLiveState({
    this.status = LiveStatus.starting,
    this.front = false,
    this.detectorReady = false,
    this.error,
    this.snapshot,
    this.curve = const [],
    this.repMarks = const [],
    this.lastRep,
    this.position,
    this.armed = false,
    this.session,
    this.frames = const [],
  });

  bool get tracking => snapshot?.tracking ?? false;
  bool get busy =>
      status == LiveStatus.finishing || status == LiveStatus.finished;

  MotionLiveState copyWith({
    LiveStatus? status,
    bool? front,
    bool? detectorReady,
    String? Function()? error,
    MotionSnapshot? snapshot,
    List<CurvePoint>? curve,
    List<double>? repMarks,
    RepReport? Function()? lastRep,
    PositionStatus? position,
    bool? armed,
    MotionSession? session,
    List<PoseFrame>? frames,
  }) => MotionLiveState(
    status: status ?? this.status,
    front: front ?? this.front,
    detectorReady: detectorReady ?? this.detectorReady,
    error: error == null ? this.error : error(),
    snapshot: snapshot ?? this.snapshot,
    curve: curve ?? this.curve,
    repMarks: repMarks ?? this.repMarks,
    lastRep: lastRep == null ? this.lastRep : lastRep(),
    position: position ?? this.position,
    armed: armed ?? this.armed,
    session: session ?? this.session,
    frames: frames ?? this.frames,
  );
}

/// Análise ao vivo: recebe as poses da câmera, analisa cada quadro e,
/// ao encerrar, salva a sessão.
class MotionLiveCubit extends Cubit<MotionLiveState> {
  /// Limite de quadros guardados (~3 min a 15 fps).
  static const maxFrames = 2700;
  static const _curveMax = 600;
  static const repCardTime = Duration(seconds: 4);

  final LivePoseSource source;
  final MovementProfile profile;
  final MotionCubit _library;
  final String? exerciseId;
  final MotionAnalyzer _analyzer;
  final PositionGate _gate;

  final _frames = <PoseFrame>[];
  final _curve = <CurvePoint>[];
  final _marks = <double>[];
  StreamSubscription<PoseFrame>? _sub;
  Timer? _repTimer;

  MotionLiveCubit({
    required this.source,
    required this.profile,
    required MotionCubit library,
    this.exerciseId,
  }) : _library = library,
       _analyzer = profile.createAnalyzer(userHeightCm: library.state.heightCm),
       _gate = PositionGate(profile),
       super(const MotionLiveState());

  Future<void> start() async {
    if (state.busy) return;
    if (!state.detectorReady) {
      source.ready.then((_) {
        if (!isClosed) emit(state.copyWith(detectorReady: true));
      });
    }
    emit(state.copyWith(status: LiveStatus.starting, error: () => null));
    await _sub?.cancel();
    try {
      await source.start(front: state.front);
      _sub = source.frames.listen(_onFrame);
      if (!isClosed) emit(state.copyWith(status: LiveStatus.running));
    } on MotionSourceError catch (e) {
      if (!isClosed) {
        emit(state.copyWith(status: LiveStatus.failed, error: () => e.message));
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          state.copyWith(
            status: LiveStatus.failed,
            error: () => 'Não foi possível abrir a câmera.',
          ),
        );
      }
    }
  }

  Future<void> switchCamera() {
    emit(state.copyWith(front: !state.front));
    return start();
  }

  void _onFrame(PoseFrame f) {
    if (isClosed || state.busy) return;
    if (!state.armed) {
      // molde: só começa a analisar com a pessoa bem posicionada
      final pos = _gate.update(f);
      emit(state.copyWith(position: pos, armed: pos.ready));
      return;
    }
    if (_frames.length < maxFrames) _frames.add(f);
    final s = _analyzer.process(f);
    final p = profile;
    if (p is RepProfile && s.tracking) {
      final v = s.metrics[p.repSignal];
      if (v != null) _curve.add((f.timestamp.inMilliseconds / 1000, v));
      if (_curve.length > _curveMax) _curve.removeAt(0);
    }
    final rep = s.completedRep;
    if (rep != null) {
      _marks.add(rep.rep.turnAt.inMilliseconds / 1000);
      _repTimer?.cancel();
      _repTimer = Timer(repCardTime, () {
        if (!isClosed) emit(state.copyWith(lastRep: () => null));
      });
    }
    emit(
      state.copyWith(
        snapshot: s,
        curve: List.unmodifiable(_curve),
        repMarks: List.unmodifiable(_marks),
        lastRep: rep == null ? null : () => rep,
      ),
    );
  }

  /// Encerra: salva a sessão ([LiveStatus.finished]) ou descarta se
  /// não houve movimento suficiente ([LiveStatus.discarded]).
  Future<void> finish() async {
    if (state.busy) return;
    emit(state.copyWith(status: LiveStatus.finishing));
    await _sub?.cancel();
    _sub = null;
    final report = _analyzer.finish();
    if (report.isEmpty || _frames.length < 10) {
      // nada a salvar: o vídeo em gravação é apagado ao fechar a câmera
      if (!isClosed) emit(state.copyWith(status: LiveStatus.discarded));
      return;
    }
    final video = await source.stopRecording();
    try {
      final frames = List<PoseFrame>.unmodifiable(_frames);
      final session = await _library.record(
        report: report,
        frames: frames,
        source: MotionSource.live,
        exerciseId: exerciseId,
        recordedVideo: video,
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            status: LiveStatus.finished,
            session: session,
            frames: frames,
          ),
        );
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          state.copyWith(
            status: LiveStatus.failed,
            error: () => 'Não foi possível salvar a análise.',
          ),
        );
      }
    }
  }

  @override
  Future<void> close() async {
    _repTimer?.cancel();
    await _sub?.cancel();
    await source.dispose();
    return super.close();
  }
}

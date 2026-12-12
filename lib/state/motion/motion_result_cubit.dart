import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../data/motion/motion_store.dart';
import 'motion_cubit.dart';
import 'motion_ports.dart';

class MotionResultState {
  final MotionSession session;

  /// Ponto da reprodução (vídeo ou só esqueleto).
  final Duration position;
  final bool playing;
  final bool hasVideo;
  final bool coachLoading;
  final String? coachError;

  const MotionResultState({
    required this.session,
    this.position = Duration.zero,
    this.playing = false,
    this.hasVideo = false,
    this.coachLoading = false,
    this.coachError,
  });

  CoachFeedback? get coach => CoachFeedback.tryParse(session.coachFeedback);

  MotionResultState copyWith({
    MotionSession? session,
    Duration? position,
    bool? playing,
    bool? hasVideo,
    bool? coachLoading,
    String? Function()? coachError,
  }) => MotionResultState(
    session: session ?? this.session,
    position: position ?? this.position,
    playing: playing ?? this.playing,
    hasVideo: hasVideo ?? this.hasVideo,
    coachLoading: coachLoading ?? this.coachLoading,
    coachError: coachError == null ? this.coachError : coachError(),
  );
}

/// Resultado de uma análise: reprodução sincronizada com o esqueleto,
/// análise do personal IA e marcação das reps pelo personal.
///
/// Os players (vídeo/animação) ficam na tela; ela informa a posição com
/// [tick] e o cubit diz o que mostrar naquele instante.
class MotionResultCubit extends Cubit<MotionResultState> {
  final MovementProfile profile;
  final List<PoseFrame> frames;
  final MotionCubit _library;

  /// Personal IA, se o Gemini estiver configurado (lido na hora do pedido).
  final CoachReview? Function() _coach;

  /// Reanálise dos quadros salvos (linha do tempo para sincronizar).
  final SessionReport report;
  final Duration length;

  MotionResultCubit({
    required this.profile,
    required this.frames,
    required MotionSession session,
    required MotionCubit library,
    required CoachReview? Function() coach,
  }) : _library = library,
       _coach = coach,
       report = profile
           .createAnalyzer(userHeightCm: library.state.heightCm)
           .analyzeAll(frames),
       length = frames.isEmpty ? Duration.zero : frames.last.timestamp,
       super(MotionResultState(session: session));

  /// Posição/estado vindos do player.
  void tick(Duration position, {bool? playing}) {
    final p = position > length ? length : position;
    if (p == state.position && (playing ?? state.playing) == state.playing) {
      return;
    }
    emit(state.copyWith(position: p, playing: playing));
  }

  void videoReady() => emit(state.copyWith(hasVideo: true));

  /// Apaga o vídeo gravado pelo app; a revisão segue pelo esqueleto.
  Future<void> deleteVideo() async {
    final s = await _library.deleteVideo(state.session);
    if (!isClosed) emit(state.copyWith(session: s, hasVideo: false));
  }

  /// Fração 0..1 da reprodução (slider).
  double get progress => length == Duration.zero
      ? 0
      : (state.position.inMicroseconds / length.inMicroseconds)
            .clamp(0, 1)
            .toDouble();

  /// Snapshot mais próximo da posição atual (busca binária).
  MotionSnapshot? get snapshot {
    final tl = report.timeline;
    if (tl.isEmpty) return null;
    var lo = 0, hi = tl.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (tl[mid].t < state.position) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return tl[lo];
  }

  /// Rep em andamento na posição atual.
  RepReport? get repNow {
    final pos = state.position;
    for (final r in report.reps) {
      if (pos >= r.rep.start && pos <= r.rep.end) return r;
    }
    return null;
  }

  Future<void> askCoach() async {
    if (state.coachLoading) return;
    final review = _coach();
    if (review == null) {
      emit(
        state.copyWith(
          coachError: () =>
              'Ative o Gemini em Configurações para receber a análise do '
              'personal IA.',
        ),
      );
      return;
    }
    emit(state.copyWith(coachLoading: true, coachError: () => null));
    try {
      final raw = await review(report);
      if (isClosed) return;
      if (raw == null) {
        emit(
          state.copyWith(
            coachLoading: false,
            coachError: () => 'O Gemini não conseguiu analisar esta série.',
          ),
        );
        return;
      }
      final session = state.session.copyWith(coachFeedback: raw);
      await _library.update(session);
      if (!isClosed) {
        emit(state.copyWith(session: session, coachLoading: false));
      }
    } catch (e) {
      if (!isClosed) {
        emit(state.copyWith(coachLoading: false, coachError: () => '$e'));
      }
    }
  }

  /// Marcação do personal para a rep [index].
  Future<void> label(int index, RepLabel label) async {
    final s = state.session;
    final session = s.copyWith(labels: {...s.labels, index: label});
    emit(state.copyWith(session: session));
    await _library.update(session);
  }
}

import '../../calibration/body_scale.dart';
import '../../calibration/view_detector.dart';
import '../../filters/one_euro_filter.dart';
import '../../pose/body_landmark.dart';
import '../../pose/pose_frame.dart';
import '../../reps/rep_counter.dart';
import '../body_view.dart';
import '../form_check.dart';
import '../movement_profile.dart';
import '../rep_report.dart';

enum MoveDirection { down, up, hold }

/// Estado ao vivo, um por quadro analisado. Campos de cada tipo de
/// análise ficam nulos/vazios nos outros tipos.
class MotionSnapshot {
  final Duration t;

  /// false quando faltam articulações visíveis neste quadro.
  final bool tracking;
  final Map<String, double> metrics;
  final BodySide side;
  final CameraView view;

  /// Quadro suavizado, para desenhar o esqueleto.
  final PoseFrame? pose;

  /// Velocidade do ponto de referência, em m/s, e o sentido.
  final double speed;
  final MoveDirection direction;

  /// Dicas ativas agora (regras sendo violadas neste momento).
  final List<String> liveCues;

  // ---- repetições
  final RepPhase phase;
  final int reps;

  /// Preenchido no quadro em que uma rep termina.
  final RepReport? completedRep;

  // ---- isométrico
  final bool inPosition;
  final double holdSeconds, goodSeconds;

  // ---- marcha
  final int steps;
  final double cadence;

  const MotionSnapshot({
    required this.t,
    required this.tracking,
    required this.metrics,
    required this.side,
    required this.view,
    this.pose,
    this.speed = 0,
    this.direction = MoveDirection.hold,
    this.liveCues = const [],
    this.phase = RepPhase.setup,
    this.reps = 0,
    this.completedRep,
    this.inPosition = false,
    this.holdSeconds = 0,
    this.goodSeconds = 0,
    this.steps = 0,
    this.cadence = 0,
  });
}

/// Resultado de uma série / sessão inteira.
class SessionReport {
  final MovementProfile profile;

  /// Um snapshot por quadro (vazio quando a análise foi ao vivo).
  final List<MotionSnapshot> timeline;

  /// Avaliação de cada rep (exercícios por repetição).
  final List<RepReport> reps;

  /// Verificações da sessão inteira (isométrico e marcha).
  final List<CheckResult> results;

  /// Números gerais (ex.: cadência, tempo na posição).
  final Map<String, double> stats;

  const SessionReport(
    this.profile, {
    this.timeline = const [],
    this.reps = const [],
    this.results = const [],
    this.stats = const {},
  });

  /// Nota 0–100: média das reps, ou as verificações da sessão.
  int get score {
    if (reps.isNotEmpty) {
      return (reps.fold<int>(0, (a, r) => a + r.score) / reps.length).round();
    }
    return results.isEmpty ? 0 : scoreOf(results);
  }

  /// Teve movimento suficiente para avaliar?
  bool get isEmpty => reps.isEmpty && results.isEmpty;

  /// Dicas da sessão, das mais frequentes para as menos.
  List<String> get topCues {
    final count = <String, int>{};
    for (final r in [...reps.expand((r) => r.results), ...results]) {
      if (!r.passed && !r.skipped && r.cue != null) {
        count[r.cue!] = (count[r.cue!] ?? 0) + 1;
      }
    }
    return (count.entries.toList()..sort((a, b) => b.value - a.value))
        .map((e) => e.key)
        .toList();
  }
}

/// Interface comum dos analisadores. Uso ao vivo: [process] a cada quadro e
/// [finish] no fim. Uso em vídeo: [analyzeAll].
abstract class MotionAnalyzer {
  MovementProfile get profile;

  MotionSnapshot process(PoseFrame frame);

  /// Fecha a sessão (inclui a última rep pendente).
  SessionReport finish({List<MotionSnapshot> timeline = const []});

  void reset();

  SessionReport analyzeAll(Iterable<PoseFrame> frames) {
    reset();
    final timeline = [for (final f in frames) process(f)];
    return finish(timeline: timeline);
  }
}

/// Preparação comum: suavização, lado visível, escala e visibilidade.
class PoseTracker {
  /// Só as articulações sem as quais o sinal da rep não existe. As demais
  /// são opcionais: se não aparecem, as verificações delas ficam de fora.
  final List<BodyJoint> requiredJoints;
  final double minLikelihood;

  /// Abaixo disso o ponto é descartado (o ML Kit sempre devolve os 33,
  /// "chutando" os que estão fora do quadro ou escondidos).
  final double visibleLikelihood;
  final PoseSmoother smoother;
  final BodyScale scale;
  final ViewDetector viewDetector = ViewDetector();

  PoseTracker({
    required this.requiredJoints,
    required double userHeightCm,
    this.minLikelihood = 0.5,
    this.visibleLikelihood = 0.5,
    PoseSmoother? smoother,
  }) : smoother = smoother ?? PoseSmoother(),
       scale = BodyScale.fromHeight(userHeightCm);

  late PoseFrame lastFrame;

  /// Devolve a [BodyView] do quadro, ou null se faltam articulações.
  BodyView? track(PoseFrame raw) {
    final frame = lastFrame = _visibleOnly(smoother.smooth(raw));
    viewDetector.observe(frame);
    final side = viewDetector.side;
    final visible = requiredJoints.every(
      (j) => frame.likelihoodOf(j.on(side)) >= minLikelihood,
    );
    if (!visible || !_anchored(frame)) return null;
    _observeScale(frame, side);
    if (!scale.ready) return null;
    return BodyView(frame, side, scale);
  }

  /// O detector acha a pessoa pelo rosto: sem cabeça no quadro ele
  /// "inventa" ombro, cotovelo e punho com confiança alta (ex.: só o braço
  /// colado na câmera). Exercícios que dependem do ombro exigem a cabeça.
  bool _anchored(PoseFrame f) {
    if (!requiredJoints.contains(BodyJoint.shoulder)) return true;
    return const [
      BodyLandmark.nose,
      BodyLandmark.leftEar,
      BodyLandmark.rightEar,
    ].any((l) => f.likelihoodOf(l) >= minLikelihood);
  }

  /// Régua em cm: o tronco; sem ele, coxa, canela ou braço.
  void _observeScale(PoseFrame f, BodySide side) {
    Landmark? at(BodyJoint j) => f[j.on(side)];
    final sh = at(BodyJoint.shoulder), hp = at(BodyJoint.hip);
    final kn = at(BodyJoint.knee), an = at(BodyJoint.ankle);
    final el = at(BodyJoint.elbow);
    if (sh != null && hp != null) {
      scale.observe(sh.xy, hp.xy);
    } else if (hp != null && kn != null) {
      scale.observeSegment(hp.xy, kn.xy, BodyScale.thighRatio);
    } else if (kn != null && an != null) {
      scale.observeSegment(kn.xy, an.xy, BodyScale.shankRatio);
    } else if (sh != null && el != null) {
      scale.observeSegment(sh.xy, el.xy, BodyScale.upperArmRatio);
    }
  }

  /// Tira os pontos pouco confiáveis ou fora da imagem: as métricas que
  /// dependem deles viram NaN e as verificações são puladas, em vez de
  /// avaliar uma posição inventada.
  PoseFrame _visibleOnly(PoseFrame f) {
    final sized = f.imageWidth > 0 && f.imageHeight > 0;
    final mx = f.imageWidth * .03, my = f.imageHeight * .03;
    return f.copyWith(
      landmarks: {
        for (final e in f.landmarks.entries)
          if (e.value.likelihood >= visibleLikelihood &&
              (!sized ||
                  e.value.x >= -mx &&
                      e.value.x <= f.imageWidth + mx &&
                      e.value.y >= -my &&
                      e.value.y <= f.imageHeight + my))
            e.key: e.value,
      },
    );
  }

  BodySide get side => viewDetector.side;
  CameraView get view => viewDetector.view;

  void reset() {
    smoother.reset();
    scale.reset();
    viewDetector.reset();
  }
}

/// Velocidade vertical suavizada (m/s, positivo = descendo na imagem).
class VerticalSpeed {
  double? _lastY;
  Duration? _lastT;
  double value = 0;

  void update(double yCm, Duration t) {
    if (yCm.isNaN) return lost();
    final lastY = _lastY, lastT = _lastT;
    _lastY = yCm;
    _lastT = t;
    if (lastY == null || lastT == null) return;
    final dt = (t - lastT).inMicroseconds / 1e6;
    if (dt <= 0) return;
    final v = (yCm - lastY) / 100 / dt;
    value = 0.6 * value + 0.4 * v;
  }

  void lost() => _lastY = null;

  MoveDirection direction(double hold) => value.abs() < hold
      ? MoveDirection.hold
      : (value > 0 ? MoveDirection.down : MoveDirection.up);

  void reset() {
    _lastY = _lastT = null;
    value = 0;
  }
}

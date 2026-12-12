import 'dart:math' as math;

import '../../math/geometry.dart';
import '../../pose/body_landmark.dart';
import '../../pose/pose_frame.dart';
import '../body_view.dart';
import '../form_check.dart';
import '../movement_profile.dart';
import 'motion_analyzer.dart';

/// Um contato do pé com o chão (passo).
class GaitStep {
  final Duration t;
  final BodySide side;

  /// Inclinação da canela da perna da frente no contato (graus).
  final double shinAngle;
  const GaitStep(this.t, this.side, this.shinAngle);
}

/// Analisador de marcha (caminhada/corrida) filmada de lado.
///
/// Passos: a distância horizontal entre os tornozelos oscila; cada pico
/// (pé da frente no ponto mais afastado) é um contato com o chão.
class GaitAnalyzer extends MotionAnalyzer {
  @override
  final GaitProfile profile;
  final PoseTracker _tracker;

  /// Separação mínima entre os pés (cm) para considerar um passo.
  final double minSeparationCm;

  final steps = <GaitStep>[];
  final _swingPeaks = {BodySide.left: <double>[], BodySide.right: <double>[]};
  final _runningFlex = {BodySide.left: 0.0, BodySide.right: 0.0};
  final _trunk = <double>[];
  final _vOsc = <double>[];
  double _hipMin = double.infinity, _hipMax = double.negativeInfinity;

  // detecção de pico da separação
  int _region = 0;
  double _peak = 0;
  Duration _peakT = Duration.zero;
  double _peakShin = double.nan;

  GaitAnalyzer(
    this.profile, {
    double userHeightCm = 170,
    this.minSeparationCm = 10,
  }) : _tracker = PoseTracker(
         requiredJoints: profile.requiredJoints,
         userHeightCm: userHeightCm,
       );

  @override
  MotionSnapshot process(PoseFrame raw) {
    final t = raw.timestamp;
    final body = _tracker.track(raw);
    if (body == null) return _snapshot(t, false, const {});
    final metrics = {for (final m in profile.metrics) m.key: m.compute(body)};

    final otherOk =
        body.likelihoodOn(BodyJoint.ankle, body.otherSide) >= 0.3 &&
        body.likelihoodOn(BodyJoint.knee, body.otherSide) >= 0.3;
    if (!otherOk) return _snapshot(t, true, metrics);

    // flexão do joelho de cada lado (pico do balanço)
    for (final s in BodySide.values) {
      final flex =
          180 - body.angleOn(s, BodyJoint.hip, BodyJoint.knee, BodyJoint.ankle);
      if (!flex.isNaN) _runningFlex[s] = math.max(_runningFlex[s]!, flex);
    }
    final lean = metrics['trunkLean'];
    if (lean != null && !lean.isNaN) _trunk.add(lean);
    final hipY = body.scale.toCm(body.p(BodyJoint.hip).y);
    _hipMin = math.min(_hipMin, hipY);
    _hipMax = math.max(_hipMax, hipY);

    // separação com sinal: positivo = pé esquerdo à frente
    final l = body.pOn(BodyJoint.ankle, BodySide.left);
    final r = body.pOn(BodyJoint.ankle, BodySide.right);
    final sep = body.scale.toCm((l.x - r.x) * body.facing);
    final h = minSeparationCm;
    final region = sep > h ? 1 : (sep < -h ? -1 : 0);

    if (region != 0 && region == _region) {
      if (sep.abs() > _peak) _trackPeak(sep, t, body, region);
    } else if (region != 0 && region != _region) {
      if (_region != 0) _registerStep();
      _region = region;
      _peak = 0;
      _trackPeak(sep, t, body, region);
    } else if (region == 0 && _region != 0 && sep.abs() < h / 2) {
      _registerStep();
      _region = 0;
      _peak = 0;
    }
    return _snapshot(t, true, metrics);
  }

  void _trackPeak(double sep, Duration t, BodyView body, int region) {
    _peak = sep.abs();
    _peakT = t;
    final side = region > 0 ? BodySide.left : BodySide.right;
    _peakShin = angleFromVertical(
      body.pOn(BodyJoint.ankle, side),
      body.pOn(BodyJoint.knee, side),
    );
  }

  void _registerStep() {
    final side = _region > 0 ? BodySide.left : BodySide.right;
    // o pico de flexão desde o último contato deste lado foi o balanço
    final hadPrevious = steps.any((s) => s.side == side);
    if (hadPrevious) _swingPeaks[side]!.add(_runningFlex[side]!);
    _runningFlex[side] = 0;
    if (steps.isNotEmpty && _hipMax > _hipMin) _vOsc.add(_hipMax - _hipMin);
    _hipMin = double.infinity;
    _hipMax = double.negativeInfinity;
    steps.add(GaitStep(_peakT, side, _peakShin));
  }

  /// Passos por minuto pelos últimos intervalos (mediana).
  double get cadence {
    if (steps.length < 3) return 0;
    final recent = steps.sublist(math.max(0, steps.length - 9));
    final gaps = [
      for (var i = 1; i < recent.length; i++)
        (recent[i].t - recent[i - 1].t).inMicroseconds / 1e6,
    ]..sort();
    final med = gaps[gaps.length ~/ 2];
    return med <= 0 ? 0 : 60 / med;
  }

  /// Diferença entre o tempo de passo começando com cada pé (%).
  double get asymmetryPct {
    final bySide = {BodySide.left: <double>[], BodySide.right: <double>[]};
    for (var i = 1; i < steps.length; i++) {
      bySide[steps[i - 1].side]!.add(
        (steps[i].t - steps[i - 1].t).inMicroseconds / 1e6,
      );
    }
    final a = _mean(bySide[BodySide.left]!), b = _mean(bySide[BodySide.right]!);
    if (a.isNaN || b.isNaN || a + b == 0) return double.nan;
    return (a - b).abs() / ((a + b) / 2) * 100;
  }

  static double _mean(List<double> v) =>
      v.isEmpty ? double.nan : v.reduce((a, b) => a + b) / v.length;

  MotionSnapshot _snapshot(
    Duration t,
    bool tracking,
    Map<String, double> metrics,
  ) => MotionSnapshot(
    t: t,
    tracking: tracking,
    metrics: metrics,
    side: _tracker.side,
    view: _tracker.view,
    pose: _tracker.lastFrame,
    steps: steps.length,
    cadence: cadence,
  );

  @override
  SessionReport finish({List<MotionSnapshot> timeline = const []}) {
    final p = profile;
    final run = p.mode == GaitMode.run;
    final swing = _mean([
      ..._swingPeaks[BodySide.left]!,
      ..._swingPeaks[BodySide.right]!,
    ]);
    final shin = _mean([
      for (final s in steps)
        if (!s.shinAngle.isNaN) s.shinAngle,
    ]);
    final stats = <String, double>{
      'passos': steps.length.toDouble(),
      'cadencia_ppm': cadence,
      'flexao_joelho_balanco_esq': _mean(_swingPeaks[BodySide.left]!),
      'flexao_joelho_balanco_dir': _mean(_swingPeaks[BodySide.right]!),
      'inclinacao_tronco': _mean(_trunk),
      'assimetria_pct': asymmetryPct,
      if (run) 'canela_no_contato': shin,
      if (run) 'oscilacao_vertical_cm': _mean(_vOsc),
    };

    final results = <CheckResult>[];
    if (steps.length >= 4) {
      CheckResult r(
        String id,
        String label,
        double v,
        bool ok,
        String cue, {
        String unit = '°',
        double weight = 1,
      }) => v.isNaN
          ? CheckResult(
              id: id,
              label: label,
              passed: false,
              measured: v,
              unit: unit,
              weight: weight,
              skipped: true,
            )
          : CheckResult(
              id: id,
              label: label,
              passed: ok,
              measured: v,
              unit: unit,
              weight: weight,
              cue: ok ? null : cue,
            );

      final c = cadence;
      results.add(
        r(
          'cadence',
          'Cadência',
          c,
          c >= p.minCadence && c <= p.maxCadence,
          c < p.minCadence
              ? (run
                    ? 'Aumente a cadência em 5–10% com passos mais curtos e rápidos.'
                    : 'Caminhe num ritmo mais ativo: mais passos por minuto.')
              : 'Cadência muito alta: alongue um pouco a passada.',
          unit: ' ppm',
          weight: 0.5,
        ),
      );
      results.add(
        r(
          'knee_swing',
          'Flexão do joelho no balanço',
          swing,
          swing >= p.minSwingKneeFlexion,
          'Dobre mais o joelho ao levar a perna à frente (evita arrastar o pé).',
        ),
      );
      final lean = _mean(_trunk);
      results.add(
        r(
          'trunk',
          'Inclinação do tronco',
          lean,
          lean <= p.maxTrunkLean,
          run
              ? 'Incline levemente a partir dos tornozelos, não da cintura.'
              : 'Caminhe mais ereto, com o olhar à frente.',
        ),
      );
      final asym = asymmetryPct;
      results.add(
        r(
          'symmetry',
          'Simetria entre as pernas',
          asym,
          asym <= p.maxAsymmetryPct,
          'Passos desiguais entre as pernas; se houver dor, procure um profissional.',
          unit: '%',
        ),
      );
      if (p.maxShinAngleAtContact != null) {
        results.add(
          r(
            'overstride',
            'Canela no contato',
            shin,
            shin <= p.maxShinAngleAtContact!,
            'O pé está pousando muito à frente do corpo: encurte a passada.',
            weight: 2,
          ),
        );
      }
      if (p.maxVerticalOscillationCm != null) {
        final osc = _mean(_vOsc);
        results.add(
          r(
            'bounce',
            'Oscilação vertical',
            osc,
            osc <= p.maxVerticalOscillationCm!,
            'Menos quique: projete o corpo para frente, não para cima.',
            unit: ' cm',
          ),
        );
      }
    }
    return SessionReport(
      profile,
      timeline: timeline,
      results: results,
      stats: stats,
    );
  }

  @override
  void reset() {
    _tracker.reset();
    steps.clear();
    for (final l in _swingPeaks.values) {
      l.clear();
    }
    _runningFlex.updateAll((_, _) => 0);
    _trunk.clear();
    _vOsc.clear();
    _hipMin = double.infinity;
    _hipMax = double.negativeInfinity;
    _region = 0;
    _peak = 0;
  }
}

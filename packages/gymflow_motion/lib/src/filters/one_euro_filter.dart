import 'dart:math' as math;

import '../pose/body_landmark.dart';
import '../pose/pose_frame.dart';

/// Filtro "1€" (Casiez et al., 2012): suaviza bastante quando o ponto
/// está parado e pouco quando está rápido, sem atraso perceptível.
class OneEuroFilter {
  final double minCutoff, beta, dCutoff;
  double? _x, _dx;
  Duration? _t;

  OneEuroFilter({this.minCutoff = 1.5, this.beta = 0.8, this.dCutoff = 1.0});

  double filter(double x, Duration t) {
    final prevT = _t, prevX = _x;
    if (prevT == null || prevX == null) {
      _x = x;
      _dx = 0;
      _t = t;
      return x;
    }
    final dt = (t - prevT).inMicroseconds / 1e6;
    if (dt <= 0) return prevX;
    _t = t;
    final aD = _alpha(dCutoff, dt);
    final dx = aD * ((x - prevX) / dt) + (1 - aD) * _dx!;
    _dx = dx;
    final a = _alpha(minCutoff + beta * dx.abs(), dt);
    return _x = a * x + (1 - a) * prevX;
  }

  void reset() => _x = _dx = _t = null;

  static double _alpha(double cutoff, double dt) {
    final tau = 1 / (2 * math.pi * cutoff);
    return 1 / (1 + tau / dt);
  }
}

/// Aplica o [OneEuroFilter] em x/y de cada ponto. Trabalha em unidades de
/// "altura da imagem" para que os parâmetros não dependam da resolução.
class PoseSmoother {
  final double minCutoff, beta;
  final _filters = <BodyLandmark, (OneEuroFilter, OneEuroFilter)>{};

  PoseSmoother({this.minCutoff = 1.5, this.beta = 2.5});

  PoseFrame smooth(PoseFrame f) {
    final h = f.imageHeight;
    final out = <BodyLandmark, Landmark>{};
    for (final e in f.landmarks.entries) {
      final (fx, fy) = _filters.putIfAbsent(
        e.key,
        () => (
          OneEuroFilter(minCutoff: minCutoff, beta: beta),
          OneEuroFilter(minCutoff: minCutoff, beta: beta),
        ),
      );
      final l = e.value;
      out[e.key] = Landmark(
        fx.filter(l.x / h, f.timestamp) * h,
        fy.filter(l.y / h, f.timestamp) * h,
        z: l.z,
        likelihood: l.likelihood,
      );
    }
    return f.copyWith(landmarks: out);
  }

  void reset() => _filters.clear();
}

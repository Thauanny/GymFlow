import 'dart:math' as math;

import 'vec2.dart';

const _radToDeg = 180 / math.pi;

/// acos em graus. Atenção: em Dart `double.nan.clamp(-1, 1)` dá 1.0, então
/// o NaN de um ponto ausente precisa ser tratado antes do clamp.
double _acosDeg(double cos) =>
    cos.isNaN ? double.nan : math.acos(cos.clamp(-1.0, 1.0)) * _radToDeg;

/// Ângulo (0–180°) no vértice [b] formado pelos segmentos b→a e b→c.
/// Ex.: cotovelo = angleAt(ombro, cotovelo, punho).
double angleAt(Vec2 a, Vec2 b, Vec2 c) {
  final v1 = a - b, v2 = c - b;
  final l = v1.length * v2.length;
  if (l == 0) return double.nan;
  return _acosDeg(v1.dot(v2) / l);
}

/// Inclinação (0–180°) do segmento [from]→[to] em relação à vertical
/// "para cima" da imagem. 0° = segmento em pé, 90° = deitado.
double angleFromVertical(Vec2 from, Vec2 to) {
  final v = to - from;
  if (v.length == 0) return double.nan;
  // vertical para cima na imagem = (0, -1)
  return _acosDeg(-v.y / v.length);
}

/// Inclinação (0–90°) do segmento em relação à horizontal, sem sentido.
double angleFromHorizontal(Vec2 a, Vec2 b) {
  final v = b - a;
  if (v.length == 0) return double.nan;
  return math.atan2(v.y.abs(), v.x.abs()) * _radToDeg;
}

/// Distância com sinal de [p] até a reta [a]→[b], em pixels.
/// Positivo = [p] está abaixo da reta na imagem (y maior), o que para
/// uma linha ombro→tornozelo significa "quadril caído".
double signedOffsetFromLine(Vec2 p, Vec2 a, Vec2 b) {
  final ab = b - a;
  final len = ab.length;
  if (len == 0) return double.nan;
  final dist = (ab.cross(p - a)).abs() / len;
  final t = ab.dot(p - a) / (len * len);
  final onLine = a + ab * t;
  return p.y >= onLine.y ? dist : -dist;
}

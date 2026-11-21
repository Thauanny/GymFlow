import 'dart:math' as math;

import '../../models/run.dart';

/// Uma leitura do GPS.
class GeoFix {
  final double lat, lng, accuracy; // accuracy em metros
  final int timeMs;
  const GeoFix(this.lat, this.lng, this.accuracy, this.timeMs);

  Map<String, dynamic> toJson() => {
    'la': lat,
    'ln': lng,
    'a': accuracy,
    't': timeMs,
  };

  static GeoFix? fromJson(Object? j) => j is Map
      ? GeoFix(
          (j['la'] as num).toDouble(),
          (j['ln'] as num).toDouble(),
          (j['a'] as num).toDouble(),
          j['t'] as int,
        )
      : null;
}

/// Distância entre dois pontos, em metros (fórmula de haversine).
double haversineM(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Soma a distância de uma corrida a partir das leituras do GPS, descartando
/// o ruído: leituras imprecisas, "tremidas" parado e saltos impossíveis.
class RunTracker {
  /// Precisão pior que isto (m) é ignorada.
  static const maxAccuracyM = 30.0;

  /// Movimento menor que isto (m) é tremida do GPS, não passo.
  static const minStepM = 4.0;

  /// Acima disto (m/s ≈ 43 km/h) é salto de sinal, não corrida.
  static const maxSpeedMs = 12.0;

  /// Sem leitura por mais que isto, o GPS parou (tela apagada, app em segundo
  /// plano): o trecho entra em linha reta e o mapa o mostra tracejado.
  static const gapMs = 15000;

  double distanceM = 0;
  final List<RoutePoint> points = [];
  GeoFix? _last;

  /// Próximo ponto começa um trecho novo (depois de pausar).
  bool _gapNext = false;

  /// Última interrupção do GPS percebida: (duração em ms, metros em linha reta).
  (int, double)? lastGap;

  /// Depois de pausar, a próxima leitura recomeça o trajeto (sem somar o
  /// deslocamento feito enquanto estava parado).
  void pause() {
    _last = null;
    _gapNext = points.isNotEmpty;
  }

  /// Devolve true se a leitura entrou na conta.
  bool add(GeoFix fix) {
    if (fix.accuracy > maxAccuracyM) return false;
    final last = _last;
    if (last == null) {
      _last = fix;
      points.add(RoutePoint(fix.lat, fix.lng, gap: _gapNext));
      _gapNext = false;
      return true;
    }
    final d = haversineM(last.lat, last.lng, fix.lat, fix.lng);
    final dtMs = fix.timeMs - last.timeMs;
    final dt = dtMs / 1000;
    if (dtMs > gapMs) {
      // O GPS ficou parado. Se o deslocamento é possível a pé, soma em linha
      // reta (melhor que perder); se não, recomeça daqui sem somar — senão
      // toda leitura seguinte seria "salto" e a corrida travaria.
      final plausible = d / dt <= maxSpeedMs;
      if (plausible) distanceM += d;
      lastGap = (dtMs, plausible ? d : 0);
      _last = fix;
      points.add(RoutePoint(fix.lat, fix.lng, gap: true));
      return true;
    }
    if (d < math.max(minStepM, fix.accuracy * .4)) return false;
    if (dt > 0 && d / dt > maxSpeedMs) return false;
    distanceM += d;
    _last = fix;
    points.add(RoutePoint(fix.lat, fix.lng));
    return true;
  }

  double get km => distanceM / 1000;

  /// Trajeto reduzido a no máximo [max] pontos (para guardar no backup),
  /// mantendo as curvas (Douglas-Peucker) e as interrupções.
  List<RoutePoint> simplified({int max = 300}) =>
      simplifyRoute(points, max: max);

  Map<String, dynamic> toJson() => {
    'd': distanceM,
    'p': [for (final p in points) p.toJson()],
    'l': ?_last?.toJson(),
    'g': _gapNext,
  };

  static RunTracker fromJson(Map<String, dynamic> j) {
    final t = RunTracker()
      ..distanceM = (j['d'] as num?)?.toDouble() ?? 0
      .._last = GeoFix.fromJson(j['l'])
      .._gapNext = j['g'] == true;
    for (final p in (j['p'] as List? ?? const [])) {
      t.points.add(RoutePoint.fromJson(p as List));
    }
    return t;
  }
}

/// Reduz o trajeto mantendo o desenho: tira os pontos quase em linha reta
/// (Douglas-Peucker), aumentando a tolerância até caber em [max]. Cada trecho
/// entre interrupções é simplificado à parte, e as interrupções ficam.
List<RoutePoint> simplifyRoute(List<RoutePoint> pts, {int max = 300}) {
  if (pts.length <= max) return List.of(pts);
  final lat0 = pts.first.lat * math.pi / 180;
  // metros numa projeção plana local (suficiente para alguns km)
  (double, double) xy(RoutePoint p) =>
      (p.lng * 111320 * math.cos(lat0), p.lat * 110540);
  double distToSeg(RoutePoint p, RoutePoint a, RoutePoint b) {
    final (px, py) = xy(p);
    final (ax, ay) = xy(a);
    final (bx, by) = xy(b);
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    var t = len2 == 0 ? 0.0 : ((px - ax) * dx + (py - ay) * dy) / len2;
    t = t.clamp(0.0, 1.0);
    final cx = ax + t * dx - px, cy = ay + t * dy - py;
    return math.sqrt(cx * cx + cy * cy);
  }

  List<RoutePoint> dp(List<RoutePoint> seg, double eps) {
    if (seg.length < 3) return seg;
    final keep = List.filled(seg.length, false)
      ..[0] = true
      ..[seg.length - 1] = true;
    final stack = <(int, int)>[(0, seg.length - 1)];
    while (stack.isNotEmpty) {
      final (a, b) = stack.removeLast();
      var far = -1.0;
      var idx = -1;
      for (var i = a + 1; i < b; i++) {
        final d = distToSeg(seg[i], seg[a], seg[b]);
        if (d > far) {
          far = d;
          idx = i;
        }
      }
      if (idx >= 0 && far > eps) {
        keep[idx] = true;
        stack
          ..add((a, idx))
          ..add((idx, b));
      }
    }
    return [
      for (var i = 0; i < seg.length; i++)
        if (keep[i]) seg[i],
    ];
  }

  // trechos contínuos (cada interrupção abre um novo)
  final segments = <List<RoutePoint>>[];
  for (final p in pts) {
    if (segments.isEmpty || p.gap) segments.add([]);
    segments.last.add(p);
  }
  var eps = 2.0;
  while (true) {
    final out = [for (final s in segments) ...dp(s, eps)];
    if (out.length <= max || eps > 500) return out;
    eps *= 1.6;
  }
}

/// Tempo de cada km já completado, interpolando o momento exato em que a
/// distância passou de cada km (s acumulados). [prev] é a distância (m) e o
/// tempo (s) da leitura anterior.
List<int> newSplits(List<int> splits, (double, int) prev, (double, int) now) {
  final out = <int>[];
  var next = (splits.length + 1) * 1000.0;
  final (d0, t0) = prev;
  final (d1, t1) = now;
  while (d1 >= next) {
    final f = d1 == d0 ? 1.0 : (next - d0) / (d1 - d0);
    out.add((t0 + (t1 - t0) * f).round());
    next += 1000;
  }
  return out;
}

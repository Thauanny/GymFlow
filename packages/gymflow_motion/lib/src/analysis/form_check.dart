import 'dart:math' as math;

import '../reps/rep_counter.dart';

/// Resultado de uma verificação (numa rep ou na série inteira).
class CheckResult {
  final String id, label;
  final bool passed;

  /// Valor medido (o pior valor, no caso de faixas e estabilidade).
  final double measured;
  final String unit;

  /// Dica de correção quando falha.
  final String? cue;
  final double weight;

  /// Não deu para medir (articulação fora do quadro): fica fora da nota.
  final bool skipped;

  const CheckResult({
    required this.id,
    required this.label,
    required this.passed,
    required this.measured,
    required this.unit,
    required this.weight,
    this.cue,
    this.skipped = false,
  });

  /// Ex.: "Cotovelo no fundo: 52°".
  String get summary => skipped
      ? '$label: não medido'
      : '$label: ${measured.toStringAsFixed(unit.trim() == 's' ? 1 : 0)}$unit';
}

/// Nota 0–100 pela soma dos pesos das verificações que passaram.
int scoreOf(Iterable<CheckResult> results) {
  final scored = results.where((r) => !r.skipped);
  final total = scored.fold<double>(0, (a, r) => a + r.weight);
  if (total == 0) return 100;
  final ok = scored
      .where((r) => r.passed)
      .fold<double>(0, (a, r) => a + r.weight);
  return (ok / total * 100).round();
}

/// Momento da repetição em que um valor é lido.
enum RepMoment { start, turn, end }

/// Uma regra de execução. Os perfis montam listas dessas regras.
sealed class FormCheck {
  final String id, label, unit;
  final double weight;
  const FormCheck({
    required this.id,
    required this.label,
    this.unit = '°',
    this.weight = 1,
  });

  CheckResult evaluate(RepData rep);

  /// O limite ajustável desta verificação (o que a calibração altera).
  double? get threshold;

  /// Cópia com outro limite (ver [threshold]).
  FormCheck withThreshold(double value);

  CheckResult result(bool ok, double v, String? cue) => CheckResult(
    id: id,
    label: label,
    passed: ok,
    measured: v,
    unit: unit,
    weight: weight,
    cue: ok ? null : cue,
  );

  CheckResult skip() => CheckResult(
    id: id,
    label: label,
    passed: false,
    measured: double.nan,
    unit: unit,
    weight: weight,
    skipped: true,
  );
}

/// Valor de uma métrica num momento da rep deve ficar entre [min] e [max].
/// Ex.: profundidade = cotovelo ≤ 90° na virada; travamento = ≥ 160° no fim.
class MomentCheck extends FormCheck {
  final String metric;
  final RepMoment moment;
  final double? min, max;
  final String? cueBelow, cueAbove;

  const MomentCheck({
    required super.id,
    required super.label,
    required this.metric,
    required this.moment,
    this.min,
    this.max,
    this.cueBelow,
    this.cueAbove,
    super.unit,
    super.weight,
  });

  @override
  CheckResult evaluate(RepData rep) {
    final s = switch (moment) {
      RepMoment.start => rep.first,
      RepMoment.turn => rep.turn,
      RepMoment.end => rep.last,
    };
    final v = s[metric];
    if (v.isNaN) return skip();
    if (min != null && v < min!) return result(false, v, cueBelow);
    if (max != null && v > max!) return result(false, v, cueAbove);
    return result(true, v, null);
  }

  @override
  double? get threshold => max ?? min;

  @override
  MomentCheck withThreshold(double value) => MomentCheck(
    id: id,
    label: label,
    metric: metric,
    moment: moment,
    min: max == null ? value : min,
    max: max != null ? value : null,
    cueBelow: cueBelow,
    cueAbove: cueAbove,
    unit: unit,
    weight: weight,
  );
}

/// A métrica deve ficar dentro da faixa durante toda a rep.
/// Ex.: quadril alinhado (nem caído, nem empinado) na flexão.
class BandCheck extends FormCheck {
  final String metric;
  final double? min, max;
  final String? cueBelow, cueAbove;

  /// Fração de quadros que pode sair da faixa (tolera ruído).
  final double tolerance;

  const BandCheck({
    required super.id,
    required super.label,
    required this.metric,
    this.min,
    this.max,
    this.cueBelow,
    this.cueAbove,
    this.tolerance = 0.1,
    super.unit,
    super.weight,
  });

  /// Falha deste valor isolado (null = dentro da faixa).
  String? cueFor(double v) {
    if (v.isNaN) return null;
    if (min != null && v < min!) return cueBelow;
    if (max != null && v > max!) return cueAbove;
    return null;
  }

  @override
  CheckResult evaluate(RepData rep) {
    final values = rep.samples.map((s) => s[metric]).where((v) => !v.isNaN);
    if (values.isEmpty) return skip();
    var below = 0, above = 0;
    var lo = double.infinity, hi = double.negativeInfinity;
    for (final v in values) {
      lo = math.min(lo, v);
      hi = math.max(hi, v);
      if (min != null && v < min!) below++;
      if (max != null && v > max!) above++;
    }
    final limit = values.length * tolerance;
    if (below > limit && below >= above) return result(false, lo, cueBelow);
    if (above > limit) return result(false, hi, cueAbove);
    // dentro da faixa: reporta o valor mais distante do centro
    final mid = ((min ?? lo) + (max ?? hi)) / 2;
    return result(true, (lo - mid).abs() > (hi - mid).abs() ? lo : hi, null);
  }

  /// Só faixas de um lado só são calibráveis.
  @override
  double? get threshold => (min != null && max != null) ? null : (max ?? min);

  @override
  BandCheck withThreshold(double value) => BandCheck(
    id: id,
    label: label,
    metric: metric,
    min: max == null ? value : min,
    max: max != null ? value : null,
    cueBelow: cueBelow,
    cueAbove: cueAbove,
    tolerance: tolerance,
    unit: unit,
    weight: weight,
  );
}

/// A métrica deve variar no máximo [maxRange] ao longo da rep.
/// Ex.: tronco parado na rosca (sem balanço), calcanhar no chão.
/// Variação (máx − mín) depois de um filtro de mediana de 5 quadros:
/// some o "pulo" de 1–2 quadros em que o detector errou o ponto, mas
/// qualquer mudança real que dure 3 quadros ou mais continua contando
/// (ex.: o cotovelo indo para frente só no topo da rosca).
double despikedRange(Iterable<double> values) {
  final v = values.toList();
  if (v.isEmpty) return 0;
  if (v.length < 5) {
    return v.reduce(math.max) - v.reduce(math.min);
  }
  var lo = double.infinity, hi = double.negativeInfinity;
  for (var i = 0; i < v.length; i++) {
    final a = math.max(0, i - 2), b = math.min(v.length, i + 3);
    final w = v.sublist(a, b)..sort();
    final m = w[w.length ~/ 2];
    if (m < lo) lo = m;
    if (m > hi) hi = m;
  }
  return hi - lo;
}

class StabilityCheck extends FormCheck {
  final String metric;
  final double maxRange;
  final String cue;

  const StabilityCheck({
    required super.id,
    required super.label,
    required this.metric,
    required this.maxRange,
    required this.cue,
    super.unit,
    super.weight,
  });

  @override
  CheckResult evaluate(RepData rep) {
    final values = rep.samples.map((s) => s[metric]).where((v) => !v.isNaN);
    if (values.isEmpty) return skip();
    final range = despikedRange(values);
    return result(range <= maxRange, range, cue);
  }

  @override
  double? get threshold => maxRange;

  @override
  StabilityCheck withThreshold(double value) => StabilityCheck(
    id: id,
    label: label,
    metric: metric,
    maxRange: value,
    cue: cue,
    unit: unit,
    weight: weight,
  );
}

enum TempoSegment { away, back }

/// Duração de uma fase. Ex.: descer em pelo menos 0,8 s.
class TempoCheck extends FormCheck {
  final TempoSegment segment;
  final double? minSeconds, maxSeconds;
  final String? cueTooFast, cueTooSlow;

  const TempoCheck({
    required super.id,
    required super.label,
    required this.segment,
    this.minSeconds,
    this.maxSeconds,
    this.cueTooFast,
    this.cueTooSlow,
    super.weight,
  }) : super(unit: ' s');

  double secondsOf(RepData rep) =>
      segment == TempoSegment.away ? rep.awaySeconds : rep.backSeconds;

  @override
  CheckResult evaluate(RepData rep) {
    final s = secondsOf(rep);
    if (minSeconds != null && s < minSeconds!) {
      return result(false, s, cueTooFast);
    }
    if (maxSeconds != null && s > maxSeconds!) {
      return result(false, s, cueTooSlow);
    }
    return result(true, s, null);
  }

  @override
  double? get threshold => minSeconds ?? maxSeconds;

  @override
  TempoCheck withThreshold(double value) => TempoCheck(
    id: id,
    label: label,
    segment: segment,
    minSeconds: minSeconds != null ? value : null,
    maxSeconds: minSeconds == null ? value : maxSeconds,
    cueTooFast: cueTooFast,
    cueTooSlow: cueTooSlow,
    weight: weight,
  );
}

/// Verificação que compara duas métricas ao longo da rep, para regras de
/// coordenação. Ex.: no stiff/terra, o quadril não pode subir muito mais
/// rápido que os ombros no começo da volta.
class CoordinationCheck extends FormCheck {
  /// Métricas de altura (cm, positivo = mais alto).
  final String leader, follower;

  /// Fração inicial da volta analisada.
  final double window;

  /// Máximo da razão subida(leader) / subida(follower).
  final double maxRatio;
  final String cue;

  const CoordinationCheck({
    required super.id,
    required super.label,
    required this.leader,
    required this.follower,
    required this.maxRatio,
    required this.cue,
    this.window = 1 / 3,
    super.weight,
  }) : super(unit: '×');

  @override
  CheckResult evaluate(RepData rep) {
    final back = rep.samples.sublist(rep.turnIndex);
    if (back.length < 3) return skip();
    final n = math.max(2, (back.length * window).round());
    final a = back.first, b = back[math.min(n, back.length - 1)];
    final dl = b[leader] - a[leader], df = b[follower] - a[follower];
    if (dl.isNaN || df.isNaN) return skip();
    if (df <= 0.5) {
      // ombros parados enquanto o quadril sobe: pior caso
      return dl > 2 ? result(false, 99, cue) : result(true, 1, null);
    }
    final ratio = dl / df;
    return result(ratio <= maxRatio, ratio, cue);
  }

  @override
  double? get threshold => maxRatio;

  @override
  CoordinationCheck withThreshold(double value) => CoordinationCheck(
    id: id,
    label: label,
    leader: leader,
    follower: follower,
    maxRatio: value,
    cue: cue,
    window: window,
    weight: weight,
  );
}

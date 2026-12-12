import 'dart:math' as math;

import '../analysis/form_check.dart';
import '../analysis/movement_profile.dart';
import '../analysis/rep_report.dart';

enum RepVerdict { correct, incorrect }

/// Marcação de uma rep pelo personal: certa, ou errada com os erros
/// (ids das verificações do perfil e/ou nomes livres).
class RepLabel {
  final RepVerdict verdict;
  final List<String> errors;
  final String? note;

  const RepLabel(this.verdict, {this.errors = const [], this.note});

  const RepLabel.correct() : this(RepVerdict.correct);

  Map<String, Object> toJson() => {
    'v': verdict.name,
    if (errors.isNotEmpty) 'e': errors,
    if (note != null && note!.isNotEmpty) 'n': note!,
  };

  factory RepLabel.fromJson(Map<String, dynamic> j) => RepLabel(
    RepVerdict.values.byName(j['v'] as String),
    errors: List<String>.from(j['e'] as List? ?? const []),
    note: j['n'] as String?,
  );
}

/// Números de uma rep guardados para calibração (sem a pose inteira).
class RepFeatures {
  final Map<String, double> start, turn, end;

  /// Mínimo e máximo de cada métrica ao longo da rep.
  final Map<String, (double, double)> ranges;
  final double awaySeconds, backSeconds;

  const RepFeatures({
    required this.start,
    required this.turn,
    required this.end,
    required this.ranges,
    required this.awaySeconds,
    required this.backSeconds,
  });

  factory RepFeatures.of(RepReport r) {
    final ranges = <String, (double, double)>{};
    for (final s in r.rep.samples) {
      for (final e in s.metrics.entries) {
        if (e.value.isNaN) continue;
        final cur = ranges[e.key];
        ranges[e.key] = cur == null
            ? (e.value, e.value)
            : (math.min(cur.$1, e.value), math.max(cur.$2, e.value));
      }
    }
    return RepFeatures(
      start: _clean(r.rep.first.metrics),
      turn: _clean(r.rep.turn.metrics),
      end: _clean(r.rep.last.metrics),
      ranges: ranges,
      awaySeconds: r.rep.awaySeconds,
      backSeconds: r.rep.backSeconds,
    );
  }

  static Map<String, double> _clean(Map<String, double> m) => {
    for (final e in m.entries)
      if (!e.value.isNaN) e.key: e.value,
  };

  /// Valor que a verificação compara com o limite (NaN se não calibrável).
  double valueFor(FormCheck c) => switch (c) {
    MomentCheck(:final metric, :final moment) =>
      switch (moment) {
            RepMoment.start => start[metric],
            RepMoment.turn => turn[metric],
            RepMoment.end => end[metric],
          } ??
          double.nan,
    BandCheck(:final metric, :final max) =>
      ranges[metric] == null
          ? double.nan
          : (max != null ? ranges[metric]!.$2 : ranges[metric]!.$1),
    StabilityCheck(:final metric) =>
      ranges[metric] == null
          ? double.nan
          : ranges[metric]!.$2 - ranges[metric]!.$1,
    TempoCheck(:final segment) =>
      segment == TempoSegment.away ? awaySeconds : backSeconds,
    CoordinationCheck() => double.nan,
  };

  Map<String, Object> toJson() => {
    's': start,
    't': turn,
    'e': end,
    'r': {
      for (final e in ranges.entries) e.key: [e.value.$1, e.value.$2],
    },
    'a': awaySeconds,
    'b': backSeconds,
  };

  factory RepFeatures.fromJson(Map<String, dynamic> j) {
    Map<String, double> m(Object? o) => {
      for (final e in (o as Map? ?? const {}).entries)
        e.key as String: (e.value as num).toDouble(),
    };
    return RepFeatures(
      start: m(j['s']),
      turn: m(j['t']),
      end: m(j['e']),
      ranges: {
        for (final e in (j['r'] as Map? ?? const {}).entries)
          e.key as String: (
            ((e.value as List)[0] as num).toDouble(),
            ((e.value as List)[1] as num).toDouble(),
          ),
      },
      awaySeconds: (j['a'] as num? ?? 0).toDouble(),
      backSeconds: (j['b'] as num? ?? 0).toDouble(),
    );
  }
}

/// Uma rep com os números e a marcação do personal.
class LabeledRep {
  final String profileId;
  final RepFeatures features;
  final RepLabel label;
  const LabeledRep(this.profileId, this.features, this.label);
}

/// Sugestão de novo limite para uma verificação.
class CalibrationSuggestion {
  final String checkId, label;
  final double current, suggested;

  /// Acerto balanceado (0–1) do limite atual e do sugerido nas reps marcadas.
  final double currentAccuracy, suggestedAccuracy;
  final int correctSamples, errorSamples;

  const CalibrationSuggestion({
    required this.checkId,
    required this.label,
    required this.current,
    required this.suggested,
    required this.currentAccuracy,
    required this.suggestedAccuracy,
    required this.correctSamples,
    required this.errorSamples,
  });

  bool get improves => suggestedAccuracy > currentAccuracy + 0.05;
}

/// Ajusta os limites das verificações a partir das reps marcadas pelos
/// personais: para cada verificação, procura o limite que melhor separa
/// as reps "certas" das marcadas com aquele erro.
abstract final class ThresholdCalibrator {
  static List<CalibrationSuggestion> suggest(
    RepProfile profile,
    Iterable<LabeledRep> reps, {
    int minPerClass = 5,
  }) {
    final mine = reps.where((r) => r.profileId == profile.id).toList();
    final out = <CalibrationSuggestion>[];
    for (final c in profile.checks) {
      final current = c.threshold;
      if (current == null) continue;
      final ok = <double>[], bad = <double>[];
      for (final r in mine) {
        final v = r.features.valueFor(c);
        if (v.isNaN) continue;
        if (r.label.verdict == RepVerdict.correct) {
          ok.add(v);
        } else if (r.label.errors.contains(c.id)) {
          bad.add(v);
        }
      }
      if (ok.length < minPerClass || bad.length < minPerClass) continue;

      // erro quando o valor passa do limite para o lado "ruim"
      final upper = _errorIsAbove(c);
      double acc(double t) {
        final tpr = bad.where((v) => upper ? v > t : v < t).length / bad.length;
        final tnr = ok.where((v) => upper ? v <= t : v >= t).length / ok.length;
        return (tpr + tnr) / 2;
      }

      final values = ([...ok, ...bad]..sort());
      var best = current, bestAcc = acc(current);
      for (var i = 1; i < values.length; i++) {
        final t = (values[i - 1] + values[i]) / 2;
        final a = acc(t);
        if (a > bestAcc) {
          best = t;
          bestAcc = a;
        }
      }
      out.add(
        CalibrationSuggestion(
          checkId: c.id,
          label: c.label,
          current: current,
          suggested: double.parse(best.toStringAsFixed(1)),
          currentAccuracy: acc(current),
          suggestedAccuracy: bestAcc,
          correctSamples: ok.length,
          errorSamples: bad.length,
        ),
      );
    }
    return out;
  }

  static bool _errorIsAbove(FormCheck c) => switch (c) {
    MomentCheck(:final max) => max != null,
    BandCheck(:final max) => max != null,
    StabilityCheck() => true,
    TempoCheck(:final minSeconds) => minSeconds == null,
    CoordinationCheck() => true,
  };
}

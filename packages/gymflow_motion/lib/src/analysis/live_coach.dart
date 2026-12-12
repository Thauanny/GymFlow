import '../reps/rep_counter.dart';
import 'form_check.dart';
import 'movement_profile.dart';
import 'rep_report.dart';

/// Correção ao vivo, durante a rep (não espera a rep terminar), com as
/// mesmas verificações e limites da nota final:
/// - faixa ([BandCheck]): avisa quando o valor sai da faixa por alguns
///   quadros seguidos (ex.: quadril caindo na flexão);
/// - estabilidade ([StabilityCheck]): avisa quando a variação dentro da rep
///   passa do limite (ex.: balanço do tronco na rosca);
/// - momento da virada ([MomentCheck] em [RepMoment.turn]): avalia assim
///   que o movimento inverte (ex.: "agache mais" já na subida).
///
/// Cada aviso fica na tela por [hold] para dar tempo de ler.
class LiveCoach {
  final RepProfile profile;
  final Duration hold;

  /// Quadros seguidos fora da faixa antes de avisar (tira o ruído).
  final int bandFrames;

  LiveCoach(
    this.profile, {
    this.hold = const Duration(milliseconds: 1500),
    this.bandFrames = 3,
  });

  RepPhase _prev = RepPhase.setup;
  final _values = <String, List<double>>{};

  final _streak = <String, int>{};
  Map<String, double>? _atExtreme;
  double? _extreme;
  final _shown = <String, ({String cue, Duration until, double weight})>{};

  static bool _inRep(RepPhase p) => p == RepPhase.away || p == RepPhase.back;

  /// Atualiza com o quadro e devolve os avisos ativos, do mais importante
  /// para o menos.
  List<String> update(Duration t, RepPhase phase, Map<String, double> m) {
    if (_inRep(phase) && !_inRep(_prev)) _startRep();
    if (_inRep(phase)) {
      for (final c in profile.checks) {
        switch (c) {
          case StabilityCheck():
            final v = m[c.metric] ?? double.nan;
            if (v.isNaN) break;
            final seen = _values.putIfAbsent(c.metric, () => [])..add(v);
            if (seen.length >= 5 && despikedRange(seen) > c.maxRange) {
              _show(c, c.cue, t);
            }
          case BandCheck():
            final cue = c.cueFor(m[c.metric] ?? double.nan);
            final n = _streak[c.id] = cue == null
                ? 0
                : (_streak[c.id] ?? 0) + 1;
            if (cue != null && n >= bandFrames) _show(c, cue, t);
          default:
        }
      }
      if (phase == RepPhase.away) _trackExtreme(m);
    }
    if (_prev == RepPhase.away && phase == RepPhase.back) _judgeTurn(t);
    _prev = phase;

    _shown.removeWhere((_, s) => t > s.until);
    final active = _shown.values.toList()
      ..sort((a, b) => b.weight.compareTo(a.weight));
    return [for (final s in active) s.cue];
  }

  void _startRep() {
    // aviso é da rep em que aconteceu: rep nova começa limpa (menos o
    // veredito da rep anterior, que fica o tempo dele na tela)
    _shown.removeWhere((k, _) => !k.startsWith('fim:'));
    _values.clear();
    _streak.clear();
    _atExtreme = null;
    _extreme = null;
  }

  /// Guarda as métricas do ponto mais extremo da ida (a virada).
  void _trackExtreme(Map<String, double> m) {
    final v = m[profile.repSignal] ?? double.nan;
    if (v.isNaN) return;
    final lower = profile.repConfig.awayIsLower;
    final e = _extreme;
    if (e == null || (lower ? v < e : v > e)) {
      _extreme = v;
      _atExtreme = Map.of(m);
    }
  }

  void _judgeTurn(Duration t) {
    final m = _atExtreme;
    if (m == null) return;
    for (final c in profile.checks) {
      if (c is! MomentCheck || c.moment != RepMoment.turn) continue;
      final v = m[c.metric] ?? double.nan;
      if (v.isNaN) continue;
      if (c.min != null && v < c.min! && c.cueBelow != null) {
        _show(c, c.cueBelow!, t);
      } else if (c.max != null && v > c.max! && c.cueAbove != null) {
        _show(c, c.cueAbove!, t);
      }
    }
  }

  /// Rep concluída: o que reprovou nela (inclusive o que só dá para
  /// julgar no fim, como estender o braço embaixo ou o ritmo da descida)
  /// aparece na hora.
  void repDone(RepReport r, Duration t) {
    for (final c in r.failed) {
      final cue = c.cue;
      if (cue == null) continue;
      _shown['fim:${c.id}'] = (cue: cue, until: t + hold, weight: c.weight);
    }
  }

  void _show(FormCheck c, String cue, Duration t) =>
      _shown[c.id] = (cue: cue, until: t + hold, weight: c.weight);

  void reset() {
    _prev = RepPhase.setup;
    _startRep();
    _shown.clear();
  }
}

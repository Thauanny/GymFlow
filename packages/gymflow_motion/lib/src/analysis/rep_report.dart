import '../reps/rep_counter.dart';
import 'form_check.dart';
import 'movement_profile.dart';

/// Avaliação de uma repetição: verificações, nota e dicas.
class RepReport {
  final RepData rep;
  final List<CheckResult> results;

  /// Velocidade de pico na fase de força, em m/s.
  final double peakConcentricSpeed;

  const RepReport({
    required this.rep,
    required this.results,
    required this.peakConcentricSpeed,
  });

  factory RepReport.evaluate(
    RepProfile profile,
    RepData rep, {
    required double peakConcentricSpeed,
  }) => RepReport(
    rep: rep,
    results: [for (final c in profile.checks) c.evaluate(rep)],
    peakConcentricSpeed: peakConcentricSpeed,
  );

  int get index => rep.index;

  int get score => scoreOf(results);

  List<CheckResult> get failed =>
      results.where((r) => !r.passed && !r.skipped).toList();

  /// Dica principal: a da verificação reprovada de maior peso.
  String? get mainCue {
    final f = failed..sort((a, b) => b.weight.compareTo(a.weight));
    return f.isEmpty ? null : f.first.cue;
  }
}

import '../analysis/form_check.dart';
import '../analysis/movement_profile.dart';

/// Um erro comum do movimento, ligado à verificação que o detecta.
class SkillError {
  final String name;

  /// Id da verificação do perfil que mede este erro (null = só observável
  /// por padrões nos números, ex.: fadiga).
  final String? checkId;
  final String why, cue;

  const SkillError({
    required this.name,
    required this.why,
    required this.cue,
    this.checkId,
  });
}

/// "Skill" de um movimento: o conhecimento de personal trainer que vai
/// junto com os números para um LLM (ex.: Gemini grátis) avaliar a série.
/// É texto curto e objetivo para caber em modelos pequenos.
class MovementSkill {
  final String profileId;
  final String goal;
  final List<String> phases;
  final List<String> keyPoints;
  final List<SkillError> errors;
  final List<String> safety;

  const MovementSkill({
    required this.profileId,
    required this.goal,
    required this.phases,
    required this.keyPoints,
    required this.errors,
    required this.safety,
  });

  /// Texto da skill, com os critérios numéricos tirados do próprio perfil
  /// (uma única fonte de verdade para regras e IA).
  String render(MovementProfile p) {
    final b = StringBuffer()
      ..writeln('# Skill: ${p.name}')
      ..writeln('Objetivo: $goal')
      ..writeln('Câmera: ${p.view.name == 'side' ? 'de lado' : 'de frente'}');
    if (p is RepProfile) {
      b.writeln(
        'Fases: "away" = ${p.awayLabel.toLowerCase()} '
        '(${p.away == LoadPhase.eccentric ? 'excêntrica' : 'concêntrica'}), '
        '"back" = ${p.backLabel.toLowerCase()}; "turn" = ponto de virada.',
      );
    }
    b
      ..writeln('\n## Fases')
      ..writeAll(phases.map((f) => '- $f\n'))
      ..writeln('\n## Pontos-chave da execução correta')
      ..writeAll(keyPoints.map((k) => '- $k\n'))
      ..writeln('\n## Métricas medidas por quadro')
      ..writeAll(
        p.metrics.map((m) => '- ${m.key}: ${m.label} (${m.unit.trim()})\n'),
      )
      ..writeln('\n## Critérios automáticos (verificações)')
      ..writeAll(_criteria(p).map((c) => '- $c\n'))
      ..writeln('\n## Erros comuns')
      ..writeAll(
        errors.map((e) {
          final m = e.checkId == null ? '' : ' [verificação: ${e.checkId}]';
          return '- ${e.name}$m — ${e.why} Dica: ${e.cue}\n';
        }),
      )
      ..writeln('\n## Segurança')
      ..writeAll(safety.map((s) => '- $s\n'));
    return b.toString();
  }

  static List<String> _criteria(MovementProfile p) => switch (p) {
    RepProfile(:final checks) => [
      for (final c in checks) '${c.id}: ${_criterion(c)}',
    ],
    HoldProfile(:final checks) => [
      for (final c in checks) '${c.id}: ${_criterion(c)} (enquanto na posição)',
    ],
    GaitProfile() => [
      'cadence: cadência entre ${p.minCadence} e ${p.maxCadence} passos/min',
      'knee_swing: flexão do joelho no balanço ≥ ${p.minSwingKneeFlexion}°',
      'trunk: inclinação média do tronco ≤ ${p.maxTrunkLean}°',
      'symmetry: diferença de tempo de passo ≤ ${p.maxAsymmetryPct}%',
      if (p.maxShinAngleAtContact != null)
        'overstride: canela no contato ≤ ${p.maxShinAngleAtContact}°',
      if (p.maxVerticalOscillationCm != null)
        'bounce: oscilação vertical ≤ ${p.maxVerticalOscillationCm} cm',
    ],
  };

  static String _range(double? min, double? max, String unit) {
    final u = unit.trim();
    if (min != null && max != null) return 'entre $min e $max $u';
    if (min != null) return '≥ $min $u';
    return '≤ $max $u';
  }

  static String _criterion(FormCheck c) => switch (c) {
    MomentCheck(:final metric, :final moment, :final min, :final max) =>
      '${c.label}: $metric em "${moment.name}" ${_range(min, max, c.unit)}',
    BandCheck(:final metric, :final min, :final max) =>
      '${c.label}: $metric o tempo todo ${_range(min, max, c.unit)}',
    StabilityCheck(:final metric, :final maxRange) =>
      '${c.label}: variação de $metric ≤ $maxRange ${c.unit.trim()}',
    TempoCheck(:final segment, :final minSeconds, :final maxSeconds) =>
      '${c.label}: fase ${segment.name} ${_range(minSeconds, maxSeconds, 's')}',
    CoordinationCheck(:final leader, :final follower, :final maxRatio) =>
      '${c.label}: no início do "back", subida de $leader ≤ $maxRatio× '
          'a de $follower',
  };
}

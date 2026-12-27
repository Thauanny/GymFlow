/// Como o aluno sentiu o treino que acabou de fazer.
enum WorkoutEffort {
  light('light', 'Leve', 'Sobrou energia', -1),
  moderate('moderate', 'Moderado', 'Na medida certa', 0),
  intense('intense', 'Intenso', 'Exigiu muito de mim', 1);

  /// [weight] mede o esforço: -1 (leve), 0 (moderado), 1 (intenso).
  final String id, label, hint;
  final int weight;
  const WorkoutEffort(this.id, this.label, this.hint, this.weight);

  static WorkoutEffort byId(String? id) => WorkoutEffort.values.firstWhere(
    (e) => e.id == id,
    orElse: () => WorkoutEffort.moderate,
  );
}

/// Avaliação de um treino concluído: o esforço sentido e, se o aluno quiser,
/// um comentário livre. A IA lê isso ao montar o próximo plano.
class WorkoutFeedback {
  final String id;
  final DateTime date;

  /// Treino avaliado (o id pode sumir quando o plano é trocado; o nome e o
  /// foco ficam para o histórico continuar legível).
  final String workoutId, workoutName, focusId;
  final WorkoutEffort effort;

  /// Comentário do aluno (opcional).
  final String notes;

  const WorkoutFeedback({
    required this.id,
    required this.date,
    required this.effort,
    this.workoutId = '',
    this.workoutName = '',
    this.focusId = '',
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'd': date.toIso8601String(),
    'e': effort.id,
    if (workoutId.isNotEmpty) 'w': workoutId,
    if (workoutName.isNotEmpty) 'n': workoutName,
    if (focusId.isNotEmpty) 'f': focusId,
    if (notes.isNotEmpty) 'c': notes,
  };

  factory WorkoutFeedback.fromJson(Map<String, dynamic> j) => WorkoutFeedback(
    id: j['id'] as String,
    date: DateTime.parse(j['d'] as String),
    effort: WorkoutEffort.byId(j['e'] as String?),
    workoutId: (j['w'] as String?) ?? '',
    workoutName: (j['n'] as String?) ?? '',
    focusId: (j['f'] as String?) ?? '',
    notes: (j['c'] as String?) ?? '',
  );
}

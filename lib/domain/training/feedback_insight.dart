import '../../core/utils/format.dart';
import '../../models/workout_feedback.dart';

/// Para onde as últimas avaliações apontam.
enum FeedbackTrend {
  /// Sem avaliações suficientes: o plano segue as regras de sempre.
  unknown(''),

  /// Vem pesando: segurar o volume e preferir movimentos mais estáveis.
  tooHard('O aluno vem achando os treinos pesados demais.'),

  /// No ponto: manter a progressão normal.
  balanced('O aluno vem achando os treinos adequados.'),

  /// Vem sobrando: pode apertar um pouco.
  tooEasy('O aluno vem achando os treinos fáceis demais.');

  /// Frase para o prompt da IA (vazia em [unknown]).
  final String note;
  const FeedbackTrend(this.note);

  bool get known => this != FeedbackTrend.unknown;
}

/// Quantas avaliações recentes entram na conta.
const feedbackSample = 4;

/// Média de esforço das últimas [sample] avaliações (-1 leve a 1 intenso).
/// Null quando ainda não há nenhuma.
double? effortAverage(
  List<WorkoutFeedback> feedback, {
  int sample = feedbackSample,
}) {
  final recent = feedback.take(sample).toList();
  if (recent.isEmpty) return null;
  final total = recent.fold(0, (a, f) => a + f.effort.weight);
  return total / recent.length;
}

/// Lê as últimas avaliações e diz se o próximo plano deve pegar mais leve,
/// manter o ritmo ou apertar. Uma avaliação só não muda nada: é preciso um
/// padrão (duas ou mais) para mexer no plano.
FeedbackTrend feedbackTrend(
  List<WorkoutFeedback> feedback, {
  int sample = feedbackSample,
}) {
  if (feedback.length < 2) return FeedbackTrend.unknown;
  final avg = effortAverage(feedback, sample: sample);
  if (avg == null) return FeedbackTrend.unknown;
  if (avg >= .5) return FeedbackTrend.tooHard;
  if (avg <= -.5) return FeedbackTrend.tooEasy;
  return FeedbackTrend.balanced;
}

/// Bloco de texto com as últimas avaliações (e o que elas indicam) para o
/// prompt da IA. Vazio quando o aluno nunca avaliou um treino.
String feedbackBrief(
  List<WorkoutFeedback> feedback, {
  int max = feedbackSample,
}) {
  final recent = feedback.take(max).toList();
  if (recent.isEmpty) return '';
  final b = StringBuffer('COMO O ALUNO AVALIOU OS ÚLTIMOS TREINOS\n');
  for (final f in recent) {
    final name = f.workoutName.isEmpty ? 'treino' : f.workoutName;
    b.write('- ${formatDate(f.date)} · $name: ${f.effort.label.toLowerCase()}');
    if (f.notes.isNotEmpty) b.write(' — "${_clean(f.notes)}"');
    b.writeln();
  }
  final trend = feedbackTrend(feedback, sample: max);
  if (trend.known) b.writeln('- no geral: ${trend.note}');
  return b.toString();
}

/// Tira quebras de linha e aspas do comentário, para não quebrar o prompt.
String _clean(String s) =>
    s.replaceAll(RegExp(r'\s+'), ' ').replaceAll('"', "'").trim();

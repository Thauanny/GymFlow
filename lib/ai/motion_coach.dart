import 'package:gymflow_motion/gymflow_motion.dart';

import 'gemini/gemini_client.dart';

/// Personal trainer por IA para a análise de movimento.
///
/// A lib `gymflow_motion` mede (ângulos, reps, verificações) e monta o
/// pedido com a skill do exercício; o Gemini só interpreta os números.
/// Nada de vídeo ou imagem sai do aparelho: cabe no plano grátis
/// (Flash/Flash-Lite) e preserva a privacidade do aluno.
class MotionCoach {
  final GeminiClient gemini;
  const MotionCoach(this.gemini);

  /// Resposta já validada, como JSON (para guardar junto da sessão).
  /// null quando o exercício não tem skill, a sessão está vazia ou a
  /// resposta veio inválida; a tela segue mostrando só as regras.
  Future<Map<String, dynamic>?> reviewRaw(
    SessionReport session, {
    String? studentNotes,
  }) async {
    final req = CoachRequest.forSession(session, studentNotes: studentNotes);
    if (req == null) return null;
    final json = await gemini.generateJson(
      system: req.system,
      user: req.user,
      schema: req.schema,
      temperature: .3,
    );
    if (CoachFeedback.tryParse(json) == null) return null;
    return Map<String, dynamic>.from(json as Map);
  }

  Future<CoachFeedback?> review(
    SessionReport session, {
    String? studentNotes,
  }) async => CoachFeedback.tryParse(
    await reviewRaw(session, studentNotes: studentNotes),
  );
}

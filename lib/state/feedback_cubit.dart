import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/storage/key_value_store.dart';
import '../domain/training/feedback_insight.dart';
import '../models/workout.dart';
import '../models/workout_feedback.dart';

const _feedbackKey = 'workout_feedback';

/// Quantas avaliações ficam guardadas (o armazenamento do navegador é curto).
const _maxStored = 60;

class FeedbackState {
  /// Da mais recente para a mais antiga.
  final List<WorkoutFeedback> items;
  const FeedbackState({this.items = const []});

  /// Avaliação mais recente de um treino (null se ele nunca foi avaliado).
  WorkoutFeedback? forWorkout(String workoutId) =>
      items.where((f) => f.workoutId == workoutId).firstOrNull;

  /// Para onde as últimas avaliações apontam.
  FeedbackTrend get trend => feedbackTrend(items);

  /// As últimas avaliações em texto, para o prompt da IA.
  String get brief => feedbackBrief(items);
}

/// Avaliações dos treinos concluídos (esforço sentido e comentário do aluno).
/// Alimentam o próximo plano: a IA lê o comentário na revisão dos exercícios e
/// a evolução segura o ritmo quando o aluno vem achando tudo pesado demais.
class FeedbackCubit extends Cubit<FeedbackState> {
  final KeyValueStore _store;
  final DateTime Function() _now;

  FeedbackCubit(this._store, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(const FeedbackState());

  void load() => emit(
    FeedbackState(
      items: _sorted(_store.readList(_feedbackKey, WorkoutFeedback.fromJson)),
    ),
  );

  List<WorkoutFeedback> _sorted(List<WorkoutFeedback> l) =>
      [...l]..sort((a, b) => b.date.compareTo(a.date));

  void _save(List<WorkoutFeedback> items) {
    final kept = items.take(_maxStored).toList();
    _store.writeList(_feedbackKey, kept.map((f) => f.toJson()));
    emit(FeedbackState(items: kept));
  }

  /// Guarda a avaliação de [workout]. Avaliar de novo o mesmo treino no mesmo
  /// dia substitui a anterior (o aluno corrigiu o que marcou).
  void add(Workout workout, WorkoutEffort effort, {String notes = ''}) {
    final now = _now();
    final entry = WorkoutFeedback(
      id: '${now.microsecondsSinceEpoch}',
      date: now,
      effort: effort,
      workoutId: workout.id,
      workoutName: workout.focus.label,
      focusId: workout.day,
      notes: notes.trim(),
    );
    _save([
      entry,
      for (final f in state.items)
        if (!(f.workoutId == workout.id && _sameDay(f.date, now))) f,
    ]);
  }

  void delete(String id) => _save([
    for (final f in state.items)
      if (f.id != id) f,
  ]);

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

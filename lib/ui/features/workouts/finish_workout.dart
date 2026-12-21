import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../models/workout.dart';
import '../../../state/progress_cubit.dart';
import '../../../state/workouts_cubit.dart';
import '../../widgets/dialogs.dart';
import 'workout_feedback_sheet.dart';

/// Salva o treino concluído no calendário de progresso (pede a duração), pede
/// a avaliação do treino e zera o checklist. Retorna se salvou.
Future<bool> finishWorkout(BuildContext context, Workout w) async {
  final minutes = await askNumber(
    context,
    title: 'Salvar no calendário',
    label: 'Duração (min)',
    initial: '45',
    confirm: 'Salvar',
  );
  if (minutes == null || !context.mounted) return false;
  context.read<ProgressCubit>().finish(w, minutes.round());
  // a avaliação é opcional: pular não desfaz o que já foi salvo
  await showWorkoutFeedbackSheet(context, w);
  for (final i in [...w.items, ...w.stretches]) {
    i.setsDone = 0;
  }
  if (context.mounted) context.read<WorkoutsCubit>().touch();
  return true;
}

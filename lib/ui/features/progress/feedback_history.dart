import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../../../domain/training/feedback_insight.dart';
import '../../../models/labels.dart';
import '../../../models/workout_feedback.dart';
import '../../../state/feedback_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/pill.dart';

/// Avaliações dos treinos: o que o aluno achou de cada um e o que isso já está
/// mudando no próximo plano.
class FeedbackHistory extends StatelessWidget {
  final int limit;
  const FeedbackHistory({this.limit = 10, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return BlocBuilder<FeedbackCubit, FeedbackState>(
      builder: (context, s) {
        if (s.items.isEmpty) {
          return AppCard(
            child: Text(
              'Ao terminar um treino, diga se ele foi leve, moderado ou '
              'intenso. O próximo plano usa isso para ajustar a dificuldade.',
              style: TextStyle(color: p.muted, height: 1.4),
            ),
          );
        }
        final trend = s.trend;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (trend.known) ...[
              AppCard(
                color: p.cardAlt,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 18, color: p.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _trendText(trend),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: p.muted,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            for (final f in s.items.take(limit)) _FeedbackTile(f),
          ],
        );
      },
    );
  }

  static String _trendText(FeedbackTrend trend) => switch (trend) {
    FeedbackTrend.tooHard =>
      'Você vem marcando os treinos como intensos: o plano vai segurar o '
          'volume e preferir exercícios mais estáveis.',
    FeedbackTrend.tooEasy =>
      'Você vem marcando os treinos como leves: o plano vai apertar um pouco '
          'na próxima evolução.',
    _ => 'Seus treinos estão no ponto: o plano segue a progressão normal.',
  };
}

class _FeedbackTile extends StatelessWidget {
  final WorkoutFeedback feedback;
  const _FeedbackTile(this.feedback);

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Apagar avaliação',
      message: 'Essa avaliação deixa de valer para o próximo plano.',
      confirm: 'Apagar',
      destructive: true,
    );
    if (ok && context.mounted) {
      context.read<FeedbackCubit>().delete(feedback.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = feedback;
    final color = switch (f.effort) {
      WorkoutEffort.light => p.muted,
      WorkoutEffort.moderate => p.accent,
      WorkoutEffort.intense => p.warn,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onLongPress: () => _delete(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    f.workoutName.isEmpty ? 'Treino' : f.workoutName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Pill(f.effort.label, color: color),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${weekdayNames[f.date.weekday - 1]}, ${formatDate(f.date)}',
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
            if (f.notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              // Barlow não tem itálico nos assets: o comentário se destaca por
              // uma barra lateral, não pela inclinação.
              Container(
                padding: const EdgeInsets.only(left: 10),
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: p.border, width: 3)),
                ),
                child: Text(
                  '"${f.notes}"',
                  style: TextStyle(fontSize: 13.5, height: 1.35, color: p.text),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

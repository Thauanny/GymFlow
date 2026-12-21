import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../models/workout.dart';
import '../../../models/workout_feedback.dart';
import '../../../state/feedback_cubit.dart';

/// Formulário de avaliação do treino que acabou: o esforço sentido (leve,
/// moderado ou intenso) e um comentário opcional. O comentário vai junto ao
/// próximo plano, para a IA levar em conta o que o aluno contou.
/// Retorna a avaliação salva (null se o aluno pulou).
Future<WorkoutEffort?> showWorkoutFeedbackSheet(
  BuildContext context,
  Workout workout,
) => showModalBottomSheet<WorkoutEffort>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _FeedbackSheet(workout: workout),
);

class _FeedbackSheet extends StatefulWidget {
  final Workout workout;
  const _FeedbackSheet({required this.workout});

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _notes = TextEditingController();
  WorkoutEffort? _effort;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    final effort = _effort;
    if (effort == null) return;
    context.read<FeedbackCubit>().add(
      widget.workout,
      effort,
      notes: _notes.text,
    );
    Navigator.pop(context, effort);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              const Text(
                'Como foi o treino?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Sua resposta ajusta o próximo plano: dificuldade, volume e '
                'escolha dos exercícios.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              for (final e in WorkoutEffort.values) ...[
                _EffortOption(
                  effort: e,
                  selected: _effort == e,
                  onTap: () => setState(() => _effort = e),
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              TextField(
                controller: _notes,
                maxLength: 300,
                maxLines: 3,
                minLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Quer contar mais? (opcional)',
                  alignLabelWithHint: true,
                  hintText:
                      'Ex.: o ombro doeu no supino, o agachamento ficou fácil, '
                      'faltou tempo para o último exercício...',
                ),
              ),
              FilledButton.icon(
                onPressed: _effort == null ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Salvar avaliação'),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Agora não'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Uma opção de esforço: rótulo, explicação curta e marca de selecionado.
class _EffortOption extends StatelessWidget {
  final WorkoutEffort effort;
  final bool selected;
  final VoidCallback onTap;
  const _EffortOption({
    required this.effort,
    required this.selected,
    required this.onTap,
  });

  static const _icons = {
    WorkoutEffort.light: Icons.sentiment_satisfied_rounded,
    WorkoutEffort.moderate: Icons.local_fire_department_rounded,
    WorkoutEffort.intense: Icons.bolt_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shape = BorderRadius.circular(16);
    return Material(
      color: selected ? p.volt.withValues(alpha: .18) : Colors.transparent,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: shape,
            border: Border.all(
              color: selected ? p.volt : p.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(_icons[effort], color: selected ? p.text : p.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      effort.label,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      effort.hint,
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_circle_rounded, color: p.volt),
            ],
          ),
        ),
      ),
    );
  }
}

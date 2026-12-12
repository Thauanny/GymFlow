import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../state/motion/motion_cubit.dart';
import '../../widgets/app_card.dart';

/// Calibração pelo personal: a partir das reps marcadas, sugere limites
/// que separam melhor as reps certas das erradas. O personal decide se
/// aplica. Os limites valem para todos os alunos deste aparelho.
class MotionCalibrationPage extends StatelessWidget {
  const MotionCalibrationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final motion = context.read<MotionCubit>();
    final reps = allProfiles.whereType<RepProfile>().toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Calibração')),
      body: BlocBuilder<MotionCubit, MotionState>(
        builder: (context, state) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Text(
              'Marque reps como certas ou erradas na tela de resultado. Com '
              'pelo menos 5 reps certas e 5 com o mesmo erro, aparece aqui '
              'uma sugestão de limite para aquela verificação.',
              style: TextStyle(color: p.muted),
            ),
            const SizedBox(height: 16),
            for (final prof in reps)
              _ProfileBlock(
                profile: prof,
                labeledCount: state.labeled
                    .where((r) => r.profileId == prof.id)
                    .length,
                suggestions: motion.suggestionsFor(prof),
                applied: state.thresholds[prof.id] ?? const {},
                onApply: (s) => motion.applySuggestion(prof.id, s),
                onReset: () => motion.resetThresholds(prof.id),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProfileBlock extends StatelessWidget {
  final RepProfile profile;
  final int labeledCount;
  final List<CalibrationSuggestion> suggestions;
  final Map<String, double> applied;
  final void Function(CalibrationSuggestion) onApply;
  final VoidCallback onReset;

  const _ProfileBlock({
    required this.profile,
    required this.labeledCount,
    required this.suggestions,
    required this.applied,
    required this.onApply,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (labeledCount == 0 && applied.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    profile.name.toUpperCase(),
                    style: AppText.display(22),
                  ),
                ),
                Text(
                  '$labeledCount reps marcadas',
                  style: TextStyle(color: p.muted, fontSize: 13),
                ),
              ],
            ),
            if (applied.isNotEmpty) ...[
              const SizedBox(height: 6),
              for (final e in applied.entries)
                Text(
                  'Ajustado: ${_label(e.key)} → ${e.value}',
                  style: TextStyle(color: p.highlight),
                ),
              TextButton(
                onPressed: onReset,
                child: const Text('Voltar aos limites padrão'),
              ),
            ],
            if (suggestions.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Ainda sem exemplos suficientes para sugerir ajustes.',
                  style: TextStyle(color: p.muted),
                ),
              ),
            for (final s in suggestions)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.label,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Atual ${s.current} (acerto '
                            '${(s.currentAccuracy * 100).round()}%) → sugerido '
                            '${s.suggested} (acerto '
                            '${(s.suggestedAccuracy * 100).round()}%) · '
                            '${s.correctSamples} certas / ${s.errorSamples} '
                            'com erro',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    if (s.improves)
                      FilledButton(
                        onPressed: () => onApply(s),
                        child: const Text('Aplicar'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _label(String checkId) =>
      profile.checks.where((c) => c.id == checkId).firstOrNull?.label ??
      checkId;
}

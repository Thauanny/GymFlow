import 'package:flutter/material.dart';

import '../../core/theme/app_palette.dart';
import '../../models/workout.dart';

/// Selo dizendo como o treino foi montado: Gemini (lima da marca) ou regras
/// do app (neutro). Fica ao lado do título. Treinos feitos à mão não mostram
/// nada.
class SourceTag extends StatelessWidget {
  final WorkoutSource? source;
  const SourceTag(this.source, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = source;
    if (s == null) return const SizedBox.shrink();
    final p = context.pal;
    final gemini = s == WorkoutSource.gemini;
    final fg = gemini ? p.onVolt : p.muted;
    return Tooltip(
      message: gemini
          ? 'Exercícios e alongamentos escolhidos com o Gemini'
          : 'Montado pelas regras do app, sem IA',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: gemini ? p.volt : p.muted.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              gemini ? Icons.auto_awesome_rounded : Icons.tune_rounded,
              size: 13,
              color: fg,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                gemini ? 'GEMINI' : 'REGRAS DO APP',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

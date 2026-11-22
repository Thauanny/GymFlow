import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../state/coach_cubit.dart';
import '../../widgets/page_body.dart';
import 'coach_actions.dart';
import 'coach_page.dart';

/// Faixa fixa no modo personal: deixa claro de quem é o treino na tela, com
/// atalhos para enviar ao aluno e voltar aos próprios treinos.
class CoachBanner extends StatelessWidget {
  const CoachBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final student = context.select<CoachCubit, String?>(
      (c) => c.state.active?.name,
    );
    final id = context.select<CoachCubit, String?>((c) => c.state.activeId);
    if (student == null || id == null) return const SizedBox.shrink();
    final p = context.pal;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: contentMaxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            narrow ? 16 : 28,
            10,
            narrow ? 16 : 28,
            0,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(
              color: p.volt.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.volt.withValues(alpha: .6)),
            ),
            child: Row(
              children: [
                Icon(Icons.groups_rounded, size: 20, color: p.text),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => openCoach(context, asCoach: true),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Treino de '),
                          TextSpan(
                            text: student,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                narrow
                    ? IconButton(
                        tooltip: 'Enviar para $student',
                        onPressed: () => sendPlanToStudent(context, id),
                        icon: const Icon(Icons.send_rounded),
                      )
                    : TextButton.icon(
                        onPressed: () => sendPlanToStudent(context, id),
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: const Text('Enviar ao aluno'),
                      ),
                IconButton(
                  tooltip: 'Voltar para os meus treinos',
                  onPressed: () => context.read<CoachCubit>().open(null),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

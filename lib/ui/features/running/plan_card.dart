import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../domain/running/interval_runner.dart';
import '../../../domain/running/run_plans.dart';
import '../../../state/runs_cubit.dart';
import '../../widgets/app_card.dart';
import 'run_session_page.dart';

/// Plano de treino de corrida: próxima sessão, progresso e troca de plano.
class PlanCard extends StatelessWidget {
  final RunsState state;
  const PlanCard(this.state, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final plan = state.plan;
    if (plan == null) {
      return AppCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('TREINO GUIADO', style: AppText.eyebrow(p.muted)),
            const SizedBox(height: 6),
            const Text(
              'Escolha um plano e o app avisa a hora de correr e de caminhar.',
              style: TextStyle(fontSize: 15, height: 1.35),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => showPlanPicker(context),
              icon: const Icon(Icons.flag_rounded),
              label: const Text('Escolher plano'),
            ),
          ],
        ),
      );
    }
    final next = state.nextSession;
    final done = state.doneSessions.length;
    final total = plan.sessions.length;
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(plan.name.toUpperCase(), style: AppText.eyebrow(p.muted)),
          const SizedBox(height: 6),
          if (next == null)
            const Text(
              'Plano concluído! Parabéns pela constância.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            )
          else ...[
            Text(
              'Semana ${plan.sessions[next].week} · treino ${plan.sessions[next].number}',
              style: AppText.display(30),
            ),
            Text(
              '${plan.sessions[next].title} · ${plan.sessions[next].minutes} min no total',
              style: TextStyle(color: p.muted, height: 1.35),
            ),
          ],
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 8,
              color: p.highlight,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$done de $total treinos feitos',
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (next != null)
                FilledButton.icon(
                  onPressed: () => openRunSession(
                    context,
                    session: plan.sessions[next],
                    sessionIndex: next,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Começar treino'),
                ),
              OutlinedButton(
                onPressed: () => showPlanPicker(context),
                child: const Text('Trocar plano'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _summary(List<Segment> segs) {
  final runs = segs.where((s) => s.kind == SegmentKind.run).length;
  return '$runs trecho(s) de corrida';
}

/// Escolha do plano (ou encerrar o atual).
Future<void> showPlanPicker(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (ctx) {
    final p = ctx.pal;
    final cubit = ctx.read<RunsCubit>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Escolha seu plano',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Trocar de plano zera o progresso do plano atual.',
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            for (final plan in runPlans)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  onTap: () {
                    cubit.selectPlan(plan.id);
                    Navigator.pop(ctx);
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(plan.name, style: AppText.display(26)),
                      Text(
                        '${plan.level} · ${plan.weeks} semanas · '
                        '${plan.sessions.length} treinos · ${_summary(plan.sessions.first.segments)} no início',
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        plan.description,
                        style: const TextStyle(height: 1.35),
                      ),
                    ],
                  ),
                ),
              ),
            if (cubit.state.plan != null)
              TextButton(
                onPressed: () {
                  cubit.clearPlan();
                  Navigator.pop(ctx);
                },
                child: const Text('Encerrar plano atual'),
              ),
          ],
        ),
      ),
    );
  },
);

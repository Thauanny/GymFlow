import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../state/runs_cubit.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/utils/run_format.dart';
import '../../widgets/app_card.dart';
import '../../widgets/page_body.dart';
import '../../widgets/section_title.dart';
import 'manual_run_sheet.dart';
import 'plan_card.dart';
import 'run_history.dart';
import 'run_session_page.dart';
import 'week_summary.dart';

/// Aba Corrida: iniciar (GPS/cronômetro), registrar à mão, ver a semana, o
/// plano guiado e o histórico.
class RunningPage extends StatelessWidget {
  const RunningPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RunsCubit, RunsState>(
      builder: (context, s) => PageBody(
        title: 'Corrida',
        subtitle: 'Meça, registre e acompanhe suas corridas.',
        children: [
          if (context.read<RunsCubit>().liveRun case final live?) ...[
            _LiveRunCard(live),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => openRunSession(context),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Iniciar corrida'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showRunSheet(context),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('Registrar'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          WeekSummary(s),
          const SizedBox(height: 12),
          PlanCard(s),
          const SectionTitle('Histórico'),
          RunHistory(s.runs),
        ],
      ),
    );
  }
}

/// A corrida ficou em andamento (o navegador fechou a página no meio).
class _LiveRunCard extends StatelessWidget {
  final Map<String, dynamic> live;
  const _LiveRunCard(this.live);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final runs = context.read<RunsCubit>();
    final km = ((live['tr'] as Map?)?['d'] as num? ?? 0) / 1000;
    final si = live['si'] as int?;
    final session = si == null ? null : runs.state.plan?.sessions[si];
    return AppCard(
      color: p.volt,
      borderColor: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CORRIDA EM ANDAMENTO',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: p.onVolt,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'A gravação foi interrompida${km > 0 ? ' com ${formatKm(km)} km' : ''}. '
            'Continue de onde parou ou descarte.',
            style: TextStyle(color: p.onVolt),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => openRunSession(
                  context,
                  session: session,
                  sessionIndex: si,
                  restore: live,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: p.onVolt,
                  foregroundColor: p.volt,
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Continuar corrida'),
              ),
              TextButton(
                onPressed: runs.clearLive,
                style: TextButton.styleFrom(foregroundColor: p.onVolt),
                child: const Text('Descartar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/utils/format.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/page_body.dart';
import '../../widgets/toast.dart';
import '../workouts/share_sheet.dart';
import 'day_ranking_section.dart';
import 'matches_section.dart';
import 'participants_section.dart';
import 'pelada_form_sheet.dart';
import 'teams_section.dart';
import 'volley_bits.dart';
import 'volley_share.dart';

/// Abre a pelada [id] (participantes, times, partidas e ranking do dia).
Future<void> openPelada(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => PeladaPage(peladaId: id)));

/// Uma pelada do começo ao fim: etapas 2 a 7 do fluxo.
class PeladaPage extends StatelessWidget {
  final String peladaId;
  const PeladaPage({required this.peladaId, super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<VolleyCubit>();
    final pelada = cubit.state.pelada(peladaId);
    if (pelada == null) {
      // apagada em outra tela: nada a mostrar
      return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    }
    return Scaffold(
      appBar: AppBar(
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Opções da pelada',
            onSelected: (value) async {
              final cubit = context.read<VolleyCubit>();
              switch (value) {
                case 'edit':
                  await showPeladaForm(context, peladaId: peladaId);
                case 'share':
                  if (!context.mounted) return;
                  await showShareSheet(
                    context,
                    title: 'Times e ranking',
                    text: peladaShareText(pelada),
                  );
                case 'finish':
                  final ok = await confirmDialog(
                    context,
                    title: 'Encerrar a pelada?',
                    message:
                        'O ranking do dia fica guardado no histórico. Dá para '
                        'reabrir depois se o jogo continuar.',
                    confirm: 'Encerrar',
                  );
                  if (ok) cubit.finishPelada(peladaId);
                case 'reopen':
                  cubit.reopenPelada(peladaId);
                case 'delete':
                  final ok = await confirmDialog(
                    context,
                    title: 'Apagar a pelada?',
                    message:
                        'Participantes, times, partidas e o ranking do dia '
                        'serão apagados. O cadastro dos jogadores fica.',
                    confirm: 'Apagar',
                    destructive: true,
                  );
                  if (!ok) return;
                  cubit.deletePelada(peladaId);
                  if (context.mounted) Navigator.pop(context);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Editar pelada')),
              const PopupMenuItem(
                value: 'share',
                child: Text('Compartilhar times e ranking'),
              ),
              if (pelada.isOpen)
                const PopupMenuItem(
                  value: 'finish',
                  child: Text('Encerrar pelada'),
                )
              else
                const PopupMenuItem(
                  value: 'reopen',
                  child: Text('Reabrir pelada'),
                ),
              const PopupMenuItem(
                value: 'delete',
                child: Text('Apagar pelada'),
              ),
            ],
          ),
        ],
      ),
      body: PageBody(
        title: formatDate(pelada.date),
        subtitle: peladaSubtitle(pelada),
        children: [
          ParticipantsSection(pelada: pelada),
          TeamsSection(pelada: pelada),
          MatchesSection(pelada: pelada),
          DayRankingSection(pelada: pelada),
          const SizedBox(height: 12),
          if (pelada.isOpen && pelada.playedMatches.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Encerrar a pelada?',
                  message:
                      'O ranking do dia fica guardado no histórico. Dá para '
                      'reabrir depois.',
                  confirm: 'Encerrar',
                );
                if (!ok || !context.mounted) return;
                context.read<VolleyCubit>().finishPelada(peladaId);
                showToast(context, 'Pelada encerrada. Ranking guardado.');
              },
              icon: const Icon(Icons.flag_rounded),
              label: const Text('Encerrar pelada'),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/pill.dart';
import '../../widgets/section_title.dart';
import '../../widgets/toast.dart';
import 'match_setup_sheet.dart';
import 'scoreboard_page.dart';

/// Etapas 4 e 6: começar partidas, voltar ao placar e seguir para a próxima.
class MatchesSection extends StatelessWidget {
  final Pelada pelada;
  const MatchesSection({required this.pelada, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final live = pelada.liveMatch;
    final played = [...pelada.playedMatches.reversed];
    final last = played.firstOrNull;
    final canPlay = pelada.teams.length >= 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Partidas',
          step: 4,
          hint: canPlay
              ? null
              : 'Monte pelo menos dois times para começar a jogar.',
          trailing: live == null
              ? FilledButton.icon(
                  onPressed: canPlay ? () => _newMatch(context) : null,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Nova partida'),
                )
              : null,
        ),
        if (live != null) _LiveCard(pelada: pelada, match: live),
        if (live == null && last?.winnerTeamId != null)
          _NextMatchShortcuts(pelada: pelada, last: last!),
        if (played.isEmpty && live == null)
          AppCard(
            child: Text(
              'Nenhuma partida ainda. Escolha os times, os sets e a pontuação '
              'para começar.',
              style: TextStyle(color: p.muted, height: 1.35),
            ),
          ),
        for (final m in played)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _MatchRow(pelada: pelada, match: m),
          ),
      ],
    );
  }

  Future<void> _newMatch(BuildContext context) async {
    final id = await showMatchSetup(context, pelada);
    if (id != null && context.mounted) {
      await openScoreboard(context, pelada.id, id);
    }
  }
}

class _LiveCard extends StatelessWidget {
  final Pelada pelada;
  final VolleyMatch match;
  const _LiveCard({required this.pelada, required this.match});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final set = match.openSet;
    final a = set?.scoreOf(match.teamAId) ?? 0;
    final b = set?.scoreOf(match.teamBId) ?? 0;
    return AppCard(
      borderColor: p.accent,
      onTap: () => openScoreboard(context, pelada.id, match.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Pill('Em andamento', icon: Icons.scoreboard_rounded),
              const Spacer(),
              Text(
                'Set ${set?.number ?? 1}',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  pelada.teamName(match.teamAId),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text('$a x $b', style: AppText.display(28)),
              Expanded(
                child: Text(
                  pelada.teamName(match.teamBId),
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => openScoreboard(context, pelada.id, match.id),
            icon: const Icon(Icons.scoreboard_rounded, size: 18),
            label: const Text('Voltar ao placar'),
          ),
        ],
      ),
    );
  }
}

/// Atalhos da etapa 6: revanche, próximo da fila e escolher times.
class _NextMatchShortcuts extends StatelessWidget {
  final Pelada pelada;
  final VolleyMatch last;
  const _NextMatchShortcuts({required this.pelada, required this.last});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<VolleyCubit>();
    final winner = last.winnerTeamId!;
    final challenger = cubit.nextChallenger(pelada.id, winner);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () =>
                _start(context, last.teamAId, last.teamBId),
            icon: const Icon(Icons.replay_rounded, size: 18),
            label: const Text('Revanche'),
          ),
          if (challenger != null && challenger != last.loserTeamId)
            OutlinedButton.icon(
              onPressed: () => _start(context, winner, challenger),
              icon: const Icon(Icons.fast_forward_rounded, size: 18),
              label: Text(
                '${pelada.teamName(winner)} x ${pelada.teamName(challenger)}',
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _start(BuildContext context, String a, String b) async {
    final match = context.read<VolleyCubit>().startMatch(
      pelada.id,
      teamAId: a,
      teamBId: b,
      config: last.config,
      firstServe: a,
    );
    if (match == null) {
      showToast(context, 'Já existe uma partida em andamento.', error: true);
      return;
    }
    await openScoreboard(context, pelada.id, match.id);
  }
}

class _MatchRow extends StatelessWidget {
  final Pelada pelada;
  final VolleyMatch match;
  const _MatchRow({required this.pelada, required this.match});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final winner = match.winnerTeamId;
    final sets = [
      for (final s in match.sets)
        '${s.scoreOf(match.teamAId)}x${s.scoreOf(match.teamBId)}',
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onLongPress: () => _delete(context),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: pelada.teamName(match.teamAId),
                        style: TextStyle(
                          fontWeight: winner == match.teamAId
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      const TextSpan(text: '  x  '),
                      TextSpan(
                        text: pelada.teamName(match.teamBId),
                        style: TextStyle(
                          fontWeight: winner == match.teamBId
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sets.join(' · '),
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (match.status == MatchStatus.wo)
            Pill('W.O.', color: p.warn)
          else if (match.config.sets > 1)
            Pill(match.setScore, color: p.muted),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Apagar a partida?',
      message: 'O placar sai do ranking do dia.',
      confirm: 'Apagar',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    context.read<VolleyCubit>().deleteMatch(pelada.id, match.id);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../../../domain/volley/volley_ranking.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/page_body.dart';
import '../../widgets/section_title.dart';
import '../coach/coach_actions.dart' show askText;
import 'add_players_sheet.dart';
import 'invite_sheet.dart';
import 'volley_bits.dart';

/// Abre o cadastro de jogadores e o ranking individual.
Future<void> openPlayers(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const PlayersPage()));

/// Jogadores do organizador: cadastro reaproveitado, convite por link e o
/// ranking que dura (presenças, vitórias e aproveitamento).
class PlayersPage extends StatelessWidget {
  const PlayersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cubit = context.watch<VolleyCubit>();
    final roster = cubit.state.roster;
    final ranking = {
      for (final s in cubit.state.playerRanking) s.playerId: s,
    };
    final archived = [
      for (final x in cubit.state.players)
        if (x.archived) x,
    ];
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        title: 'Jogadores',
        subtitle:
            'Cada jogador é um registro com identificador próprio, '
            'reaproveitado em todas as peladas.',
        actions: [
          FilledButton.icon(
            onPressed: () => showPlayerForm(context),
            icon: const Icon(Icons.person_add_alt_rounded, size: 18),
            label: const Text('Novo jogador'),
          ),
        ],
        children: [
          const _OrganizerCard(),
          const SectionTitle('Cadastro'),
          if (roster.isEmpty)
            AppCard(
              child: Text(
                'Nenhum jogador cadastrado. Crie aqui ou cole a lista do '
                'grupo ao montar a pelada.',
                style: TextStyle(color: p.muted, height: 1.35),
              ),
            )
          else
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final player in roster)
                    _PlayerRow(
                      player: player,
                      standing: ranking[player.id],
                    ),
                ],
              ),
            ),
          const SectionTitle(
            'Ranking dos jogadores',
            hint:
                'Os times mudam a cada pelada; o do jogador dura: presenças, '
                'vitórias e aproveitamento.',
          ),
          const _PlayerRanking(),
          if (archived.isNotEmpty) ...[
            const SectionTitle('Fora da lista'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final player in archived)
                    ListTile(
                      dense: true,
                      title: Text(player.name),
                      trailing: TextButton(
                        onPressed: () => context
                            .read<VolleyCubit>()
                            .archivePlayer(player.id, archived: false),
                        child: const Text('Voltar à lista'),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nome do organizador: aparece no convite que o jogador recebe.
class _OrganizerCard extends StatelessWidget {
  const _OrganizerCard();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final name = context.watch<VolleyCubit>().state.organizer;
    return AppCard(
      onTap: () async {
        final value = await askText(
          context,
          title: 'Seu nome',
          label: 'Como o grupo te conhece',
          initial: name,
        );
        if (value == null || !context.mounted) return;
        context.read<VolleyCubit>().setOrganizer(value);
      },
      child: Row(
        children: [
          Icon(Icons.badge_outlined, color: p.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Quem organiza' : name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  'Vai no convite que você manda para cada jogador.',
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Icon(Icons.edit_rounded, size: 16, color: p.muted),
        ],
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  final VolleyPlayer player;
  final PlayerStanding? standing;
  const _PlayerRow({required this.player, this.standing});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = standing;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      title: Row(
        children: [
          Flexible(
            child: Text(
              player.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 8),
          LevelChip(player.level),
        ],
      ),
      subtitle: Text(
        s == null
            ? 'Ainda não jogou nenhuma pelada'
            : '${s.peladas} ${s.peladas == 1 ? 'pelada' : 'peladas'} · '
                  '${s.wins}V ${s.losses}D'
                  '${player.invitedAt == null ? '' : ' · convite enviado em ${formatDate(player.invitedAt!)}'}',
        style: TextStyle(color: p.muted, fontSize: 12),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Opções de ${player.name}',
        onSelected: (value) async {
          final cubit = context.read<VolleyCubit>();
          switch (value) {
            case 'edit':
              await showPlayerForm(context, playerId: player.id);
            case 'invite':
              await showInvite(context, player.id);
            case 'archive':
              cubit.archivePlayer(player.id);
            case 'delete':
              final ok = await confirmDialog(
                context,
                title: 'Apagar ${player.name}?',
                message:
                    'O registro e as participações dele nas peladas serão '
                    'apagados. Para só tirar da lista, use "Tirar da lista".',
                confirm: 'Apagar',
                destructive: true,
              );
              if (ok) cubit.deletePlayer(player.id);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Editar')),
          PopupMenuItem(value: 'invite', child: Text('Convidar por link')),
          PopupMenuItem(value: 'archive', child: Text('Tirar da lista')),
          PopupMenuItem(value: 'delete', child: Text('Apagar')),
        ],
      ),
    );
  }
}

class _PlayerRanking extends StatelessWidget {
  const _PlayerRanking();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final ranking = context.watch<VolleyCubit>().state.playerRanking;
    if (ranking.isEmpty) {
      return AppCard(
        child: Text(
          'O ranking individual aparece depois da primeira pelada com '
          'partidas.',
          style: TextStyle(color: p.muted, height: 1.35),
        ),
      );
    }
    return AppCard(
      child: Column(
        children: [
          for (var i = 0; i < ranking.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${i + 1}º',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: i == 0 ? p.accent : p.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      ranking[i].name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      '${ranking[i].peladas}',
                      style: TextStyle(color: p.muted, fontSize: 12.5),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${ranking[i].wins}V',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      ranking[i].matches == 0
                          ? '—'
                          : '${(ranking[i].winRate * 100).round()}%',
                      style: TextStyle(color: p.muted, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              const SizedBox(width: 28),
              Expanded(
                child: Text(
                  'jogador',
                  style: TextStyle(color: p.muted, fontSize: 11),
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  'peladas',
                  style: TextStyle(color: p.muted, fontSize: 11),
                ),
              ),
              SizedBox(
                width: 44,
                child: Text(
                  'vitórias',
                  style: TextStyle(color: p.muted, fontSize: 11),
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(
                  'aprov.',
                  style: TextStyle(color: p.muted, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

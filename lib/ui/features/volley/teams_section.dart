import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../domain/volley/team_balancer.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/section_title.dart';
import '../../widgets/toast.dart';
import '../coach/coach_actions.dart' show askText;
import '../workouts/share_sheet.dart';
import 'volley_bits.dart';
import 'volley_share.dart';

/// Sorteia (ou re-sorteia) os times da pelada, avisando quando já há
/// partidas jogadas. Usado pela seção de times e pelo resumo do dia.
Future<void> drawTeams(BuildContext context, Pelada pelada) async {
  final cubit = context.read<VolleyCubit>();
  if (pelada.teamCount < 1) {
    showToast(
      context,
      'Marque pelo menos ${pelada.teamSize} presentes (ou escolha time '
      'incompleto).',
      error: true,
    );
    return;
  }
  if (pelada.teams.isNotEmpty && pelada.playedMatches.isNotEmpty) {
    final ok = await confirmDialog(
      context,
      title: 'Sortear os times de novo?',
      message:
          'As partidas já jogadas continuam no histórico, mas os times '
          'mudam de escalação. Para substituir uma pessoa só, troque o '
          'jogador em vez de sortear tudo.',
      confirm: 'Sortear',
    );
    if (!ok) return;
  }
  cubit.generateTeams(pelada.id);
}

/// Etapa 3: times equilibrados, com força à vista, novo sorteio e troca
/// manual de jogadores. Com [step] nulo some o número da etapa.
class TeamsSection extends StatelessWidget {
  final Pelada pelada;
  final int? step;
  const TeamsSection({required this.pelada, this.step, super.key});

  /// Pesos do dia (o nível copiado na participação).
  Map<String, int> get _weights => {
    for (final part in pelada.participants) part.playerId: part.level.weight,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final weights = _weights;
    final leftovers = pelada.present.length % pelada.teamSize;
    final maxStrength = pelada.teamSize * 5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Times',
          step: step,
          hint: pelada.teams.isEmpty
              ? 'Sorteio equilibrado pelos níveis, com variação a cada vez.'
              : 'Toque no nome para renomear e no jogador para trocar.',
          trailing: FilledButton.icon(
            onPressed: () => drawTeams(context, pelada),
            icon: const Icon(Icons.casino_rounded, size: 18),
            label: Text(pelada.teams.isEmpty ? 'Sortear' : 'Sortear de novo'),
          ),
        ),
        if (leftovers > 0 || pelada.present.length < pelada.teamSize) ...[
          _ReserveModePicker(pelada: pelada),
          const SizedBox(height: 12),
        ],
        if (pelada.teams.isEmpty)
          AppCard(
            child: Text(
              'Nenhum time montado. Marque quem chegou e toque em Sortear.',
              style: TextStyle(color: p.muted, height: 1.35),
            ),
          )
        else ...[
          for (var i = 0; i < pelada.teams.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TeamCard(
                pelada: pelada,
                team: pelada.teams[i],
                index: i,
                weights: weights,
                maxStrength: maxStrength,
                showAverage: _unevenSizes,
              ),
            ),
          if (pelada.reserves.isNotEmpty) _ReservesCard(pelada: pelada),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => showShareSheet(
              context,
              title: 'Times da pelada',
              text: teamsShareText(pelada),
            ),
            icon: const Icon(Icons.ios_share_rounded, size: 18),
            label: const Text('Compartilhar times'),
          ),
        ],
      ],
    );
  }

  /// Times com tamanhos diferentes: a comparação justa é pela média.
  bool get _unevenSizes =>
      pelada.teams.map((t) => t.playerIds.length).toSet().length > 1;
}

class _ReserveModePicker extends StatelessWidget {
  final Pelada pelada;
  const _ReserveModePicker({required this.pelada});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Sobrou gente', style: TextStyle(color: p.muted)),
        const SizedBox(height: 8),
        SegmentedButton<ReserveMode>(
          segments: [
            for (final m in ReserveMode.values)
              ButtonSegment(value: m, label: Text(m.label)),
          ],
          selected: {pelada.reserveMode},
          onSelectionChanged: (v) =>
              context.read<VolleyCubit>().setReserveMode(pelada.id, v.first),
        ),
      ],
    );
  }
}

class _TeamCard extends StatelessWidget {
  final Pelada pelada;
  final VolleyTeam team;
  final int index;
  final Map<String, int> weights;
  final int maxStrength;
  final bool showAverage;

  const _TeamCard({
    required this.pelada,
    required this.team,
    required this.index,
    required this.weights,
    required this.maxStrength,
    required this.showAverage,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final color = teamColor(context, index);
    return AppCard(
      borderColor: color.withValues(alpha: .5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final name = await askText(
                      context,
                      title: 'Nome do time',
                      label: 'Como chamar este time',
                      initial: team.name,
                    );
                    if (name == null || !context.mounted) return;
                    context.read<VolleyCubit>().renameTeam(
                      pelada.id,
                      team.id,
                      name,
                    );
                  },
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          team.name.toUpperCase(),
                          style: AppText.display(22),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.edit_rounded, size: 14, color: p.muted),
                    ],
                  ),
                ),
              ),
              Text(
                '${team.playerIds.length} ${team.playerIds.length == 1 ? 'jogador' : 'jogadores'}',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          StrengthBar(
            strength: TeamBalancer.strength(team.playerIds, weights),
            average: TeamBalancer.average(team.playerIds, weights),
            max: maxStrength.toDouble(),
            showAverage: showAverage,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in team.playerIds)
                _PlayerChip(pelada: pelada, playerId: id, fromTeam: team.id),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReservesCard extends StatelessWidget {
  final Pelada pelada;
  const _ReservesCard({required this.pelada});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AppCard(
      color: p.cardAlt,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RESERVAS', style: AppText.eyebrow(p.muted)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in pelada.reserves)
                _PlayerChip(pelada: pelada, playerId: id, fromTeam: null),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Entram no rodízio: toque em quem vai entrar para trocar com um '
            'jogador do time.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
          ),
        ],
      ),
    );
  }
}

/// Jogador dentro de um time: toque para trocar, mover ou mandar ao banco.
class _PlayerChip extends StatelessWidget {
  final Pelada pelada;
  final String playerId;
  final String? fromTeam;

  const _PlayerChip({
    required this.pelada,
    required this.playerId,
    required this.fromTeam,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final part = pelada.participant(playerId);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _options(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: p.cardAlt,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              part?.name ?? 'Jogador',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (part != null) ...[
              const SizedBox(width: 8),
              LevelChip(part.level),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _options(BuildContext context) async {
    final cubit = context.read<VolleyCubit>();
    final name = pelada.participant(playerId)?.name ?? 'Jogador';
    final others = [
      for (final t in pelada.teams)
        if (t.id != fromTeam) t,
    ];
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                name,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text('Trocar sem refazer o sorteio'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Trocar com outro jogador'),
              onTap: () => Navigator.pop(ctx, 'swap'),
            ),
            for (final t in others)
              ListTile(
                leading: const Icon(Icons.login_rounded),
                title: Text('Mover para ${t.name}'),
                onTap: () => Navigator.pop(ctx, 'move:${t.id}'),
              ),
            if (fromTeam != null)
              ListTile(
                leading: const Icon(Icons.event_seat_rounded),
                title: const Text('Mandar para o banco'),
                onTap: () => Navigator.pop(ctx, 'bench'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'bench') {
      cubit.movePlayer(pelada.id, playerId, null);
      return;
    }
    if (action.startsWith('move:')) {
      cubit.movePlayer(pelada.id, playerId, action.substring(5));
      return;
    }
    final other = await _pickOther(context);
    if (other == null || !context.mounted) return;
    cubit.swapPlayers(pelada.id, playerId, other);
  }

  /// Escolhe com quem trocar (outro time ou o banco).
  Future<String?> _pickOther(BuildContext context) {
    final options = <(String, String)>[
      for (final t in pelada.teams)
        if (t.id != fromTeam)
          for (final id in t.playerIds)
            (id, '${pelada.participant(id)?.name ?? 'Jogador'} · ${t.name}'),
      for (final id in pelada.reserves)
        (id, '${pelada.participant(id)?.name ?? 'Jogador'} · reserva'),
    ];
    return showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Trocar com quem?'),
        children: [
          if (options.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Não há outro jogador para trocar.'),
            ),
          for (final o in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, o.$1),
              child: Text(o.$2),
            ),
        ],
      ),
    );
  }
}

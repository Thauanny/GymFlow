import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../models/volley.dart';
import '../../widgets/app_card.dart';
import '../../widgets/section_title.dart';
import 'teams_edit_page.dart';
import 'teams_section.dart';
import 'volley_bits.dart';

/// Resumo dos times com a pelada em andamento: uma linha por time, só para
/// lembrar quem joga onde. A edição inteira mora em [TeamsEditPage].
class TeamsOverview extends StatelessWidget {
  final Pelada pelada;
  const TeamsOverview({required this.pelada, super.key});

  String get _hint {
    final t = pelada.teams.length;
    final r = pelada.reserves.length;
    return [
      '$t ${t == 1 ? 'time' : 'times'}',
      if (r > 0) '$r ${r == 1 ? 'reserva' : 'reservas'}',
    ].join(' · ');
  }

  List<String> _names(Iterable<String> ids) => [
    for (final id in ids) pelada.participant(id)?.name ?? 'Jogador',
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Times do dia',
          hint: _hint,
          trailing: OutlinedButton.icon(
            onPressed: () => openTeamsEditor(context, pelada.id),
            icon: const Icon(Icons.groups_rounded, size: 18),
            label: const Text('Editar times'),
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < pelada.teams.length; i++)
                _TeamLine(
                  color: teamColor(context, i),
                  name: pelada.teams[i].name,
                  players: _names(pelada.teams[i].playerIds),
                ),
              if (pelada.reserves.isNotEmpty)
                _TeamLine(
                  color: p.muted,
                  name: 'Reservas',
                  players: _names(pelada.reserves),
                ),
            ],
          ),
        ),
        if (pelada.matches.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => drawTeams(context, pelada),
              icon: const Icon(Icons.casino_rounded, size: 18),
              label: const Text('Sortear de novo'),
            ),
          ),
      ],
    );
  }
}

class _TeamLine extends StatelessWidget {
  final Color color;
  final String name;
  final List<String> players;
  const _TeamLine({
    required this.color,
    required this.name,
    required this.players,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.toUpperCase(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    letterSpacing: .3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  players.join(' · '),
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../domain/volley/volley_ranking.dart';
import '../../../models/volley.dart';
import '../../widgets/app_card.dart';
import '../../widgets/section_title.dart';
import '../workouts/share_sheet.dart';
import 'volley_bits.dart';
import 'volley_share.dart';

/// Etapas 6 e 7: o ranking do dia, que vira o histórico da pelada.
class DayRankingSection extends StatelessWidget {
  final Pelada pelada;
  const DayRankingSection({required this.pelada, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final table = VolleyRanking.ofDay(pelada);
    final played = table.where((t) => t.played > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Ranking do dia',
          step: 5,
          hint: 'Vitórias, saldo de sets, saldo de pontos e confronto direto.',
        ),
        if (played.isEmpty)
          AppCard(
            child: Text(
              'O ranking aparece assim que a primeira partida terminar.',
              style: TextStyle(color: p.muted, height: 1.35),
            ),
          )
        else ...[
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                const _HeaderRow(),
                const SizedBox(height: 6),
                for (var i = 0; i < table.length; i++)
                  _StandingRow(
                    position: i + 1,
                    standing: table[i],
                    name: pelada.teamName(table[i].teamId),
                    color: teamColor(
                      context,
                      pelada.teams.indexWhere(
                        (t) => t.id == table[i].teamId,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => showShareSheet(
              context,
              title: 'Ranking do dia',
              text: rankingShareText(pelada),
            ),
            icon: const Icon(Icons.ios_share_rounded, size: 18),
            label: const Text('Compartilhar ranking'),
          ),
        ],
      ],
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  @override
  Widget build(BuildContext context) {
    final style = AppText.eyebrow(context.pal.muted).copyWith(fontSize: 10);
    return Row(
      children: [
        const SizedBox(width: 26),
        Expanded(child: Text('TIME', style: style)),
        SizedBox(width: 34, child: Text('V', style: style)),
        SizedBox(width: 34, child: Text('D', style: style)),
        SizedBox(width: 44, child: Text('SETS', style: style)),
        SizedBox(width: 48, child: Text('PTS', style: style)),
      ],
    );
  }
}

class _StandingRow extends StatelessWidget {
  final int position;
  final TeamStanding standing;
  final String name;
  final Color color;

  const _StandingRow({
    required this.position,
    required this.standing,
    required this.name,
    required this.color,
  });

  String _signed(int v) => v > 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final strong = TextStyle(
      fontWeight: FontWeight.w800,
      color: position == 1 ? p.text : p.text,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: Text(
              '$positionº',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: position == 1 ? p.accent : p.muted,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    name,
                    overflow: TextOverflow.ellipsis,
                    style: strong,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 34, child: Text('${standing.wins}', style: strong)),
          SizedBox(
            width: 34,
            child: Text(
              '${standing.losses}',
              style: TextStyle(color: p.muted),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              _signed(standing.setDiff),
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              _signed(standing.pointDiff),
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

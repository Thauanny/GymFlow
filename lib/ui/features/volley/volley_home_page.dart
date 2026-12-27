import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/format.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/page_body.dart';
import '../../widgets/pill.dart';
import '../../widgets/section_title.dart';
import 'pelada_form_sheet.dart';
import 'pelada_page.dart';
import 'player_card_page.dart';
import 'players_page.dart';
import 'volley_bits.dart';

/// Tela inicial do vôlei: a pelada de hoje, as anteriores e os jogadores.
class VolleyHomePage extends StatelessWidget {
  const VolleyHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<VolleyCubit>().state;
    final open = s.openPelada;
    // tudo que não está em destaque entra no histórico, inclusive outra
    // pelada aberta de outro dia
    final past = [
      for (final p in s.peladas)
        if (p.id != open?.id) p,
    ];
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        title: 'Vôlei',
        subtitle: 'Organize a pelada: times equilibrados, placar e ranking.',
        children: [
          if (s.link != null) const _MyCardBanner(),
          const _NewPeladaButton(),
          if (open != null) ...[
            const SectionTitle('Pelada de hoje'),
            _PeladaCard(open),
          ],
          const SectionTitle('Jogadores'),
          const _PlayersCard(),
          if (past.isNotEmpty) ...[
            const SectionTitle('Histórico'),
            for (final p in past)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _PeladaCard(p),
              ),
          ],
          if (s.peladas.isEmpty) const _EmptyHint(),
        ],
      ),
    );
  }
}

class _NewPeladaButton extends StatelessWidget {
  const _NewPeladaButton();

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: () async {
        final id = await showPeladaForm(context);
        if (id != null && context.mounted) openPelada(context, id);
      },
      icon: const Icon(Icons.add_rounded),
      label: const Text('Nova pelada'),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _PeladaCard extends StatelessWidget {
  final Pelada pelada;
  const _PeladaCard(this.pelada);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final matches = pelada.playedMatches.length;
    return AppCard(
      onTap: () => openPelada(context, pelada.id),
      borderColor: pelada.isOpen ? p.accent : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatDate(pelada.date),
                  style: AppText.display(26),
                ),
              ),
              if (pelada.isOpen)
                Pill('Em aberto', icon: Icons.play_arrow_rounded)
              else
                Pill(
                  '$matches ${matches == 1 ? 'partida' : 'partidas'}',
                  icon: Icons.sports_volleyball_rounded,
                  color: p.muted,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            peladaSubtitle(pelada),
            style: TextStyle(color: p.muted, fontSize: 13.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Pill(
                '${pelada.present.length} presentes',
                icon: Icons.group_rounded,
                color: p.muted,
              ),
              if (pelada.teams.isNotEmpty)
                Pill(
                  '${pelada.teams.length} times',
                  icon: Icons.shield_rounded,
                  color: p.muted,
                ),
              if (pelada.liveMatch != null)
                Pill('Partida em andamento', icon: Icons.scoreboard_rounded),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayersCard extends StatelessWidget {
  const _PlayersCard();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.watch<VolleyCubit>().state;
    final ranking = s.playerRanking;
    final top = ranking.take(3).toList();
    return AppCard(
      onTap: () => openPlayers(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${s.roster.length} no cadastro',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'O cadastro é reaproveitado entre as peladas. Cada jogador tem um '
            'registro próprio, então dois nomes iguais não se misturam.',
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.35),
          ),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final st in top)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        st.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${st.wins} ${st.wins == 1 ? 'vitória' : 'vitórias'} · '
                      '${st.peladas} ${st.peladas == 1 ? 'pelada' : 'peladas'}',
                      style: TextStyle(color: p.muted, fontSize: 12.5),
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

/// Aparece no aparelho de quem abriu um convite de jogador.
class _MyCardBanner extends StatelessWidget {
  const _MyCardBanner();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final link = context.watch<VolleyCubit>().state.link;
    if (link == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        color: p.softTints.first,
        borderColor: p.accent,
        onTap: () => openPlayerCard(context),
        child: Row(
          children: [
            Icon(Icons.badge_rounded, color: p.text),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ficha de ${link.playerName}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${link.card.peladas} presenças · '
                    '${link.card.wins} vitórias',
                    style: TextStyle(color: p.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.muted),
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Text(
        'Comece criando a pelada: data, local e modalidade. Depois você '
        'cadastra quem vai, o app monta os times equilibrados e você só marca '
        'o placar.',
        style: TextStyle(color: p.muted, height: 1.4),
      ),
    );
  }
}

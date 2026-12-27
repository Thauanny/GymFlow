import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/format.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/page_body.dart';
import '../../widgets/section_title.dart';

/// Abre a ficha do jogador guardada neste aparelho (quem abriu um convite).
Future<void> openPlayerCard(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const PlayerCardPage()));

/// Visão do jogador: presenças, vitórias e as peladas que o organizador
/// mandou no convite. É só leitura — quem organiza a pelada é o outro lado.
class PlayerCardPage extends StatelessWidget {
  const PlayerCardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final link = context.watch<VolleyCubit>().state.link;
    if (link == null) {
      return Scaffold(
        appBar: AppBar(),
        body: PageBody(
          title: 'Minha ficha',
          children: [
            Text(
              'Nenhuma ficha neste aparelho. Peça ao organizador da pelada o '
              'seu link.',
              style: TextStyle(color: p.muted, height: 1.4),
            ),
          ],
        ),
      );
    }
    final card = link.card;
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        title: link.playerName,
        subtitle: link.organizer.isEmpty
            ? 'Ficha recebida em ${formatDate(link.claimedAt)}'
            : '${link.organizer} · ficha recebida em '
                  '${formatDate(link.claimedAt)}',
        children: [
          AppCard(
            child: Row(
              children: [
                Expanded(child: _Stat('${card.peladas}', 'presenças')),
                Expanded(child: _Stat('${card.wins}', 'vitórias')),
                Expanded(child: _Stat('${card.losses}', 'derrotas')),
                Expanded(
                  child: _Stat(
                    card.matches == 0
                        ? '—'
                        : '${(card.winRate * 100).round()}%',
                    'aprov.',
                  ),
                ),
              ],
            ),
          ),
          if (card.history.isNotEmpty) ...[
            const SectionTitle('Peladas'),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (final h in card.history)
                    ListTile(
                      dense: true,
                      title: Text(
                        formatDate(h.date),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          if (h.place.isNotEmpty) h.place,
                          if (h.teamName.isNotEmpty) h.teamName,
                        ].join(' · '),
                        style: TextStyle(color: p.muted, fontSize: 12.5),
                      ),
                      trailing: Text(
                        '${h.wins}V ${h.losses}D',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            'Esta ficha é a foto do seu registro no dia em que o organizador '
            'mandou o link: ela não se atualiza sozinha, porque o GymFlow '
            'ainda não tem conta nem servidor. Peça um link novo quando quiser '
            'os números em dia. Quando a conta existir, ela se liga a este '
            'mesmo registro e o histórico continua.',
            style: TextStyle(color: p.muted, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: 'Tirar a ficha deste aparelho?',
                message:
                    'A ficha some daqui. O seu registro continua com o '
                    'organizador, que pode mandar o link de novo.',
                confirm: 'Tirar',
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              context.read<VolleyCubit>().clearLink();
              if (context.mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Não sou eu'),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value, label;
  const _Stat(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: AppText.display(30)),
        Text(
          label.toUpperCase(),
          style: AppText.eyebrow(p.muted).copyWith(fontSize: 10),
        ),
      ],
    );
  }
}

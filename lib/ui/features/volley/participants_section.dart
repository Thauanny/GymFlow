import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/section_title.dart';
import 'add_players_sheet.dart';
import 'volley_bits.dart';

/// Etapa 2: quem está na pelada e quem já chegou. Com [step] nulo some o
/// número da etapa (a edição depois que a pelada já começou).
class ParticipantsSection extends StatelessWidget {
  final Pelada pelada;
  final int? step;
  const ParticipantsSection({required this.pelada, this.step, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cubit = context.read<VolleyCubit>();
    final list = [...pelada.participants]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Participantes',
          step: step,
          hint: teamMathHint(pelada),
          trailing: FilledButton.icon(
            onPressed: () => showAddPlayers(context, pelada.id),
            icon: const Icon(Icons.person_add_alt_rounded, size: 18),
            label: const Text('Adicionar'),
          ),
        ),
        if (list.isEmpty)
          AppCard(
            child: Text(
              'Nenhum jogador ainda. Adicione do cadastro, crie na hora ou '
              'cole a lista do grupo.',
              style: TextStyle(color: p.muted, height: 1.35),
            ),
          )
        else ...[
          Row(
            children: [
              TextButton.icon(
                onPressed: () => cubit.setAllPresent(pelada.id, true),
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('Todos chegaram'),
              ),
              TextButton(
                onPressed: () => cubit.setAllPresent(pelada.id, false),
                child: const Text('Ninguém'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final part in list)
                  _ParticipantRow(pelada: pelada, part: part),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Só você vê o nível de cada um. Toque no nível para ajustar como '
            'a pessoa está hoje, sem mexer no cadastro dela.',
            style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
          ),
        ],
      ],
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  final Pelada pelada;
  final Participation part;
  const _ParticipantRow({required this.pelada, required this.part});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cubit = context.read<VolleyCubit>();
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Checkbox(
        value: part.present,
        onChanged: (v) => cubit.togglePresence(pelada.id, part.playerId, v),
      ),
      title: Text(
        part.name,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: part.present ? p.text : p.muted,
          decoration: part.present ? null : TextDecoration.lineThrough,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _changeLevel(context),
            child: LevelChip(part.level),
          ),
          IconButton(
            tooltip: 'Tirar da pelada',
            icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
            onPressed: () =>
                cubit.removeParticipant(pelada.id, part.playerId),
          ),
        ],
      ),
    );
  }

  Future<void> _changeLevel(BuildContext context) async {
    final cubit = context.read<VolleyCubit>();
    final level = await showDialog<VolleyLevel>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Nível de ${part.name} hoje'),
        children: [
          for (final l in VolleyLevel.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, l),
              child: Row(
                children: [
                  Expanded(child: Text(l.label)),
                  if (l == part.level)
                    Icon(Icons.check_rounded, color: ctx.pal.accent),
                ],
              ),
            ),
        ],
      ),
    );
    if (level == null) return;
    cubit.setDayLevel(pelada.id, part.playerId, level);
  }
}

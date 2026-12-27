import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../state/volley_cubit.dart';
import '../../widgets/page_body.dart';
import 'participants_section.dart';
import 'teams_section.dart';

/// Abre a edição de participantes e times da pelada [id].
Future<void> openTeamsEditor(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => TeamsEditPage(peladaId: id)));

/// Participantes e times em tela própria: com a pelada rolando, a tela
/// principal fica só com partidas e ranking, e o cadastro vive aqui.
class TeamsEditPage extends StatelessWidget {
  final String peladaId;
  const TeamsEditPage({required this.peladaId, super.key});

  @override
  Widget build(BuildContext context) {
    final pelada = context.watch<VolleyCubit>().state.pelada(peladaId);
    if (pelada == null) {
      // apagada em outra tela: nada a mostrar
      return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    }
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        title: 'Editar times',
        subtitle: 'Quem chegou, como estão os times e quem fica de fora.',
        children: [
          ParticipantsSection(pelada: pelada),
          TeamsSection(pelada: pelada),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Pronto'),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../state/nav_cubit.dart';
import '../features/catalog/catalog_page.dart';

/// A partir desta largura a navegação vai para a barra superior (estilo site).
const wideBreakpoint = 960.0;

/// Todas as telas principais (barra superior em telas largas).
const navDestinations = <(AppTab, IconData, String)>[
  (AppTab.home, Icons.home_rounded, 'Início'),
  (AppTab.workouts, Icons.event_available_rounded, 'Treinos'),
  (AppTab.running, Icons.directions_run_rounded, 'Corrida'),
  (AppTab.equipment, Icons.fitness_center_rounded, 'Academia'),
  (AppTab.explore, Icons.explore_rounded, 'Explorar'),
  (AppTab.progress, Icons.insights_rounded, 'Progresso'),
];

/// Barra inferior do celular: no máximo 5 destinos (regra de usabilidade do
/// Material). "Explorar" é consulta, não rotina: fica no menu.
final bottomDestinations = [
  for (final d in navDestinations)
    if (d.$1 != AppTab.explore) d,
];

/// Abre "Explorar": como aba em telas largas; como página (com voltar) no
/// celular, onde a aba não existe na barra inferior.
void openExplore(BuildContext context) {
  if (MediaQuery.sizeOf(context).width >= wideBreakpoint) {
    context.read<NavCubit>().go(AppTab.explore);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Explorar exercícios')),
        body: const CatalogPage(),
      ),
    ),
  );
}

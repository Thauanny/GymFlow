import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../../../data/coach/plan_package.dart';
import '../../../models/student.dart';
import '../../../state/coach_cubit.dart';
import '../../../state/nav_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/page_body.dart';
import '../../widgets/pill.dart';
import '../../widgets/section_title.dart';
import 'coach_actions.dart';

/// Abre "Personal trainer". Com [asCoach] abre direto na visão do personal.
Future<void> openCoach(BuildContext context, {bool? asCoach}) => Navigator.of(
  context,
).push(MaterialPageRoute(builder: (_) => CoachPage(asCoach: asCoach)));

/// Duas visões da mesma troca de arquivos:
/// - Sou personal: alunos, montar/evoluir o treino de cada um e enviar.
/// - Sou aluno: receber o treino do personal e devolver o progresso.
class CoachPage extends StatefulWidget {
  final bool? asCoach;
  const CoachPage({this.asCoach, super.key});

  @override
  State<CoachPage> createState() => _CoachPageState();
}

class _CoachPageState extends State<CoachPage> {
  late bool _coach =
      widget.asCoach ?? context.read<CoachCubit>().state.students.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        title: 'Personal trainer',
        subtitle: _coach
            ? 'Monte e evolua o treino dos seus alunos e envie pronto.'
            : 'Receba o treino do seu personal e devolva o seu progresso.',
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.person_rounded),
                label: Text('Sou aluno'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.groups_rounded),
                label: Text('Sou personal'),
              ),
            ],
            selected: {_coach},
            onSelectionChanged: (v) => setState(() => _coach = v.first),
          ),
          if (_coach) const _CoachView() else const _StudentView(),
        ],
      ),
    );
  }
}

// =================================================================== Aluno

class _StudentView extends StatelessWidget {
  const _StudentView();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.watch<CoachCubit>().state;
    final link = s.link;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.activeId != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              'Você está montando o treino de ${s.active?.name}. Ao receber '
              'um treino como aluno, o app volta para os seus treinos.',
              style: TextStyle(color: p.warn),
            ),
          ),
        const SectionTitle('Receber treino', step: 1),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Seu personal te mandou um arquivo de treino? Abra aqui: ele '
                'vira o seu plano, como se você tivesse montado. Dá para '
                'treinar, editar, trocar exercícios e evoluir normalmente. O '
                'plano atual fica guardado no histórico.',
                style: TextStyle(color: p.muted, height: 1.35),
              ),
              if (link != null) ...[
                const SizedBox(height: 12),
                Pill(
                  link.coachName.isEmpty
                      ? 'Último treino recebido em ${formatDate(link.receivedAt)}'
                      : '${link.coachName} · recebido em '
                            '${formatDate(link.receivedAt)}',
                  icon: Icons.verified_rounded,
                  color: p.highlight,
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => receiveCoachFile(context, PackageKind.plan),
                icon: const Icon(Icons.file_open_rounded),
                label: const Text('Abrir arquivo do personal'),
              ),
            ],
          ),
        ),
        const SectionTitle('Pedir evolução', step: 2),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quando for hora de evoluir, envie o seu treino de volta: vão '
                'junto as cargas que você usou, os treinos feitos e o seu '
                'peso. O personal ajusta e te manda a versão nova.',
                style: TextStyle(color: p.muted, height: 1.35),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => sendProgressToCoach(context),
                icon: const Icon(Icons.send_rounded),
                label: Text(
                  link == null || link.coachName.isEmpty
                      ? 'Enviar meu treino ao personal'
                      : 'Enviar meu treino para ${link.coachName}',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ================================================================= Personal

class _CoachView extends StatelessWidget {
  const _CoachView();

  Future<void> _add(BuildContext context) async {
    final name = await askText(
      context,
      title: 'Novo aluno',
      label: 'Nome do aluno',
      confirm: 'Adicionar',
    );
    if (name == null || !context.mounted) return;
    final coach = context.read<CoachCubit>();
    final s = coach.addStudent(name);
    _openStudent(context, s);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = context.watch<CoachCubit>().state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Como funciona'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, t) in const [
                'Abra um aluno: o app inteiro passa a mostrar a academia, os '
                    'dias e os treinos dele.',
                'Escolha os equipamentos e monte o plano (gerado ou à mão), '
                    'como faria para você.',
                'Envie o arquivo pelo WhatsApp. O aluno abre em "Sou aluno" e '
                    'o treino vira dele.',
                'Para evoluir: o aluno te devolve o arquivo com as cargas, '
                    'você usa "Evoluir" e envia de novo.',
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}.',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t,
                          style: TextStyle(color: p.muted, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              _CoachNameRow(name: s.coachName),
            ],
          ),
        ),
        SectionTitle(
          'Alunos',
          hint: s.students.isEmpty ? null : '${s.students.length} no total',
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    receiveCoachFile(context, PackageKind.progress),
                icon: const Icon(Icons.move_to_inbox_rounded),
                label: const Text('Receber do aluno'),
              ),
              FilledButton.icon(
                onPressed: () => _add(context),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Novo aluno'),
              ),
            ],
          ),
        ),
        if (s.students.isEmpty)
          AppCard(
            child: Text(
              'Nenhum aluno ainda. Adicione o primeiro para montar o treino '
              'dele.',
              style: TextStyle(color: p.muted),
            ),
          ),
        for (final st in s.students)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _StudentCard(st, active: st.id == s.activeId),
          ),
        if (s.activeId != null) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () {
              context.read<CoachCubit>().open(null);
              Navigator.of(context).popUntil((r) => r.isFirst);
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Voltar para os meus treinos'),
          ),
        ],
      ],
    );
  }
}

/// Abre o espaço do aluno e leva para a aba Treinos (ou Academia, se ele
/// ainda não tem equipamentos).
void _openStudent(BuildContext context, Student s) {
  final coach = context.read<CoachCubit>();
  coach.open(s.id);
  context.read<NavCubit>().go(
    coach.workoutCount(s.id) == 0 ? AppTab.equipment : AppTab.workouts,
  );
  Navigator.of(context).popUntil((r) => r.isFirst);
}

class _CoachNameRow extends StatelessWidget {
  final String name;
  const _CoachNameRow({required this.name});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      children: [
        Icon(Icons.badge_rounded, size: 18, color: p.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name.isEmpty
                ? 'Seu nome não está definido (o aluno vê quem mandou).'
                : 'Seu nome para os alunos: $name',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: name.isEmpty ? p.warn : p.text,
            ),
          ),
        ),
        TextButton(
          onPressed: () async {
            final v = await askText(
              context,
              title: 'Seu nome',
              label: 'Aparece para o aluno',
              initial: name,
            );
            if (v != null && context.mounted) {
              context.read<CoachCubit>().setCoachName(v);
            }
          },
          child: Text(name.isEmpty ? 'Definir' : 'Mudar'),
        ),
      ],
    );
  }
}

class _StudentCard extends StatelessWidget {
  final Student s;
  final bool active;
  const _StudentCard(this.s, {required this.active});

  Future<void> _menu(BuildContext context, String action) async {
    final coach = context.read<CoachCubit>();
    switch (action) {
      case 'rename':
        final v = await askText(
          context,
          title: 'Renomear aluno',
          label: 'Nome do aluno',
          initial: s.name,
        );
        if (v != null) coach.renameStudent(s.id, v);
      case 'delete':
        final ok = await confirmDialog(
          context,
          title: 'Excluir ${s.name}?',
          message:
              'Os treinos, a academia e o histórico desse aluno serão apagados '
              'deste aparelho. Os dados no celular do aluno não mudam.',
          confirm: 'Excluir',
          destructive: true,
        );
        if (ok) await coach.removeStudent(s.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final count = context.read<CoachCubit>().workoutCount(s.id);
    final status = [
      count == 0 ? 'Sem treino' : '$count treino(s)',
      s.sentAt == null
          ? 'nunca enviado'
          : 'enviado em ${formatDate(s.sentAt!)}',
      if (s.receivedAt != null) 'retorno em ${formatDate(s.receivedAt!)}',
    ].join(' · ');
    return AppCard(
      borderColor: active ? p.volt : null,
      borderWidth: active ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: p.cardAlt,
                child: Text(
                  s.name.characters.first.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            s.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 8),
                          Pill('Aberto', color: p.highlight),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status,
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Mais opções',
                onSelected: (a) => _menu(context, a),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Renomear')),
                  PopupMenuItem(value: 'delete', child: Text('Excluir')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _openStudent(context, s),
                icon: const Icon(Icons.edit_note_rounded),
                label: Text(count == 0 ? 'Montar treino' : 'Abrir treino'),
              ),
              OutlinedButton.icon(
                onPressed: count == 0
                    ? null
                    : () => sendPlanToStudent(context, s.id),
                icon: const Icon(Icons.send_rounded),
                label: const Text('Enviar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

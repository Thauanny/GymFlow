import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../../../data/backup/file_io.dart';
import '../../../data/coach/plan_package.dart';
import '../../../models/labels.dart';
import '../../../models/workout.dart';
import '../../../state/coach_cubit.dart';
import '../../../state/nav_cubit.dart';
import '../../widgets/toast.dart';

/// Personal: gera o arquivo com o plano do aluno e abre a folha de
/// compartilhar (WhatsApp, e-mail, Drive...) ou baixa o arquivo.
Future<void> sendPlanToStudent(BuildContext context, String studentId) async {
  final coach = context.read<CoachCubit>();
  final s = coach.state.byId(studentId);
  final pkg = coach.planFor(studentId);
  if (s == null) return;
  if (pkg == null) {
    showToast(
      context,
      '${s.name} ainda não tem treino. Monte o plano antes de enviar.',
      error: true,
    );
    return;
  }
  try {
    await downloadTextFile(pkg.fileName, pkg.encode());
    coach.markSent(studentId);
    if (context.mounted) {
      showToast(
        context,
        'Treino de ${s.name} pronto. Envie o arquivo para o aluno abrir em '
        '"Personal trainer › Receber treino".',
      );
    }
  } on UnsupportedError catch (e) {
    if (context.mounted) showToast(context, '$e', error: true);
  }
}

/// Aluno: gera o arquivo com o plano atual, cargas e treinos feitos para o
/// personal evoluir.
Future<void> sendProgressToCoach(BuildContext context) async {
  final coach = context.read<CoachCubit>();
  String? name;
  if (coach.state.link == null) {
    name = await askText(
      context,
      title: 'Seu nome',
      label: 'Como o personal vai te identificar',
      confirm: 'Continuar',
    );
    if (name == null || !context.mounted) return;
  }
  final pkg = coach.progressForCoach(name: name);
  if (pkg == null) {
    showToast(context, 'Você ainda não tem treino para enviar.', error: true);
    return;
  }
  try {
    await downloadTextFile(pkg.fileName, pkg.encode());
    if (context.mounted) {
      showToast(
        context,
        'Arquivo pronto. Envie para o seu personal abrir no GymFlow dele.',
      );
    }
  } on UnsupportedError catch (e) {
    if (context.mounted) showToast(context, '$e', error: true);
  }
}

/// Abre um arquivo de treino, mostra a prévia e aplica. [expect] restringe o
/// tipo (aluno recebe plano; personal recebe retorno).
Future<void> receiveCoachFile(BuildContext context, PackageKind expect) async {
  final coach = context.read<CoachCubit>();
  try {
    final content = await pickTextFile();
    if (content == null || !context.mounted) return;
    final pkg = PlanPackage.decode(content);
    if (pkg.kind != expect) {
      showToast(
        context,
        pkg.kind == PackageKind.plan
            ? 'Esse arquivo é um treino para o aluno. Abra em '
                  '"Personal trainer › Sou aluno".'
            : 'Esse arquivo é o retorno de um aluno. Abra em '
                  '"Personal trainer › Sou personal".',
        error: true,
      );
      return;
    }
    final ok = await _confirmPackage(context, pkg);
    if (!ok || !context.mounted) return;
    await coach.receive(pkg);
    if (!context.mounted) return;
    context.read<NavCubit>().go(AppTab.workouts);
    showToast(
      context,
      pkg.kind == PackageKind.plan
          ? 'Treino recebido! Ele já é o seu plano da semana.'
          : 'Retorno de ${coach.state.active?.name ?? 'aluno'} recebido. '
                'Agora é só evoluir e enviar de novo.',
    );
    // fecha a página do personal para mostrar os treinos
    Navigator.of(context).popUntil((r) => r.isFirst);
  } on PackageException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  } on UnsupportedError catch (e) {
    if (context.mounted) showToast(context, '$e', error: true);
  }
}

Future<bool> _confirmPackage(BuildContext context, PlanPackage pkg) async {
  final coach = context.read<CoachCubit>();
  final isPlan = pkg.kind == PackageKind.plan;
  final known = coach.studentFor(pkg);
  final title = isPlan ? 'Receber treino?' : 'Receber retorno do aluno?';
  final from = isPlan
      ? (pkg.coachName.isEmpty ? 'Seu personal' : pkg.coachName)
      : (pkg.studentName.isEmpty ? 'Aluno' : pkg.studentName);
  final message = isPlan
      ? 'O treino vai substituir o seu plano atual, que fica guardado no '
            'histórico. Equipamentos, dias e perfil também passam a ser os '
            'que o personal escolheu.'
      : known != null
      ? 'O plano, as cargas e os treinos feitos de ${known.name} vão '
            'substituir os que estão aqui. O plano anterior fica no histórico.'
      : '$from ainda não está na sua lista: vai ser adicionado como aluno.';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$from · enviado em ${formatDate(pkg.sentAt)}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              for (final w in _sorted(pkg.workouts)) _WorkoutLine(w),
              const SizedBox(height: 12),
              Text(message, style: TextStyle(color: ctx.pal.muted)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Receber'),
        ),
      ],
    ),
  );
  return ok == true;
}

List<Workout> _sorted(List<Workout> ws) =>
    [...ws]..sort((a, b) => (a.weekday ?? 8).compareTo(b.weekday ?? 8));

class _WorkoutLine extends StatelessWidget {
  final Workout w;
  const _WorkoutLine(this.w);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final day = w.weekday == null ? 'Sem dia' : weekdayNames[w.weekday! - 1];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              day,
              style: TextStyle(fontWeight: FontWeight.w800, color: p.muted),
            ),
          ),
          Expanded(child: Text(w.name, overflow: TextOverflow.ellipsis)),
          Text(
            '${w.items.length} ex.',
            style: TextStyle(color: p.muted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

/// Pede um texto curto (nome do aluno, do personal...). Null se cancelado.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String confirm = 'Salvar',
}) async {
  final c = TextEditingController(text: initial);
  final v = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (t) => Navigator.pop(ctx, t),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text),
          child: Text(confirm),
        ),
      ],
    ),
  );
  c.dispose();
  final t = v?.trim();
  return t == null || t.isEmpty ? null : t;
}

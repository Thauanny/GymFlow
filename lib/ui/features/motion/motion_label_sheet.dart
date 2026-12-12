import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gymflow_motion/gymflow_motion.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../state/motion/rep_label_cubit.dart';

/// Marcação de uma rep pelo personal: certa, ou errada com os erros.
/// Essas marcações calibram os limites (ver tela de calibração).
/// Estado do formulário no [RepLabelCubit].
Future<RepLabel?> showRepLabelSheet(
  BuildContext context, {
  required MovementProfile profile,
  required RepReport rep,
  RepLabel? current,
}) => showModalBottomSheet<RepLabel>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => BlocProvider(
    create: (_) => RepLabelCubit(
      current: current,
      failed: rep.failed.map((f) => f.id).toSet(),
    ),
    child: _LabelSheet(profile: profile, rep: rep, current: current),
  ),
);

class _LabelSheet extends StatefulWidget {
  final MovementProfile profile;
  final RepReport rep;
  final RepLabel? current;
  const _LabelSheet({required this.profile, required this.rep, this.current});

  @override
  State<_LabelSheet> createState() => _LabelSheetState();
}

class _LabelSheetState extends State<_LabelSheet> {
  // Só o controlador do texto fica aqui; o resto está no cubit.
  late final _note = TextEditingController(text: widget.current?.note);

  /// Erros que dá para marcar: as verificações do perfil e os erros da
  /// skill que não têm verificação (ex.: fadiga).
  List<(String, String)> get _options {
    final p = widget.profile;
    final checks = p is RepProfile ? p.checks : const <FormCheck>[];
    final skill = movementSkills[p.id];
    return [
      for (final c in checks) (c.id, c.label),
      for (final e in skill?.errors ?? const <SkillError>[])
        if (e.checkId == null) (e.name, e.name),
    ];
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final cubit = context.read<RepLabelCubit>();
    final state = context.watch<RepLabelCubit>().state;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('REP ${widget.rep.index}', style: AppText.display(28)),
          const SizedBox(height: 4),
          Text(
            'Sua avaliação como personal ajusta os limites da análise '
            'automática.',
            style: TextStyle(color: p.muted),
          ),
          const SizedBox(height: 14),
          SegmentedButton<RepVerdict>(
            emptySelectionAllowed: true,
            segments: const [
              ButtonSegment(
                value: RepVerdict.correct,
                icon: Icon(Icons.check_rounded),
                label: Text('Certa'),
              ),
              ButtonSegment(
                value: RepVerdict.incorrect,
                icon: Icon(Icons.close_rounded),
                label: Text('Errada'),
              ),
            ],
            selected: {?state.verdict},
            onSelectionChanged: (s) =>
                cubit.setVerdict(s.isEmpty ? null : s.first),
          ),
          if (state.verdict == RepVerdict.incorrect) ...[
            const SizedBox(height: 14),
            Text('O QUE ESTAVA ERRADO', style: AppText.eyebrow(p.muted)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (id, label) in _options)
                  FilterChip(
                    label: Text(label),
                    selected: state.errors.contains(id),
                    onSelected: (v) => cubit.toggleError(id, v),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Observação (opcional)',
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: state.verdict == null
                  ? null
                  : () => Navigator.of(context).pop(cubit.build(_note.text)),
              child: const Text('Salvar marcação'),
            ),
          ),
        ],
      ),
    );
  }
}

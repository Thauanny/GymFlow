import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';

/// Etapa 1: criar a pelada (data, local e modalidade). Com [peladaId] edita
/// uma já criada. Devolve o id da pelada (null se a pessoa fechou a folha).
Future<String?> showPeladaForm(BuildContext context, {String? peladaId}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BlocProvider.value(
        value: context.read<VolleyCubit>(),
        child: _PeladaForm(peladaId: peladaId),
      ),
    );

class _PeladaForm extends StatefulWidget {
  final String? peladaId;
  const _PeladaForm({this.peladaId});

  @override
  State<_PeladaForm> createState() => _PeladaFormState();
}

class _PeladaFormState extends State<_PeladaForm> {
  late final Pelada? _existing = widget.peladaId == null
      ? null
      : context.read<VolleyCubit>().state.pelada(widget.peladaId!);

  late DateTime _date = _existing?.date ?? DateTime.now();
  late final TextEditingController _place = TextEditingController(
    text: _existing?.place ?? '',
  );
  late VolleyMode _mode = _existing?.mode ?? VolleyMode.areia;
  late int _teamSize = _existing?.teamSize ?? _mode.defaultTeamSize;
  late int _sets = _existing?.sets ?? 1;
  late SetEndRule _rule = _existing?.rule ?? SetEndRule.advantage;

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _save() {
    final cubit = context.read<VolleyCubit>();
    final existing = _existing;
    if (existing != null) {
      cubit.updatePelada(
        existing.id,
        date: _date,
        place: _place.text,
        mode: _mode,
        teamSize: _teamSize,
        sets: _sets,
        rule: _rule,
      );
      Navigator.pop(context, existing.id);
      return;
    }
    final pelada = cubit.createPelada(
      date: _date,
      place: _place.text,
      mode: _mode,
      teamSize: _teamSize,
      sets: _sets,
      rule: _rule,
    );
    Navigator.pop(context, pelada.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _existing == null ? 'Nova pelada' : 'Editar pelada',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_rounded, size: 18),
                label: Text('Data: ${formatDate(_date)}'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _place,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Local',
                  hintText: 'Praia de Camburi, quadra do clube...',
                ),
              ),
              const SizedBox(height: 18),
              Text('Modalidade', style: TextStyle(color: p.muted)),
              const SizedBox(height: 8),
              SegmentedButton<VolleyMode>(
                segments: [
                  for (final m in VolleyMode.values)
                    ButtonSegment(
                      value: m,
                      icon: Icon(
                        m == VolleyMode.areia
                            ? Icons.beach_access_rounded
                            : Icons.sports_volleyball_rounded,
                      ),
                      label: Text(m.label),
                    ),
                ],
                selected: {_mode},
                onSelectionChanged: (v) => setState(() {
                  _mode = v.first;
                  _teamSize = _mode.defaultTeamSize;
                }),
              ),
              const SizedBox(height: 16),
              Text('Tamanho do time', style: TextStyle(color: p.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final size in _mode.teamSizes)
                    ChoiceChip(
                      label: Text('${size}x$size'),
                      selected: _teamSize == size,
                      onSelected: (_) => setState(() => _teamSize = size),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Sets por partida', style: TextStyle(color: p.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in const [1, 3, 5])
                    ChoiceChip(
                      label: Text(n == 1 ? 'Set único' : '$n sets'),
                      selected: _sets == n,
                      onSelected: (_) => setState(() => _sets = n),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Fim do set', style: TextStyle(color: p.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in SetEndRule.values)
                    ChoiceChip(
                      label: Text(r.label),
                      selected: _rule == r,
                      onSelected: (_) => setState(() => _rule = r),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                switch (_rule) {
                  SetEndRule.advantage =>
                    'Regra oficial: ${_mode.points}x${_mode.points - 1} '
                        'continua, ${_mode.points + 1}x${_mode.points - 1} '
                        'encerra.',
                  SetEndRule.direct =>
                    'Vence quem chegar primeiro a ${_mode.points} pontos.',
                  SetEndRule.cappedAdvantage =>
                    'Diferença de 2, com teto em ${_mode.points + 5} pontos.',
                },
                style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
              ),
              const SizedBox(height: 10),
              Text(
                'Pontuação padrão do ${_mode.label.toLowerCase()}: '
                '${_mode.points} pontos por set e '
                '${_mode.decisivePoints} no decisivo. Dá para mudar em cada '
                'partida.',
                style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.35),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _save,
                child: Text(_existing == null ? 'Criar pelada' : 'Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

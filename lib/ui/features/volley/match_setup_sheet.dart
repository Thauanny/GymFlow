import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';

/// Etapa 4: configurar a partida (times, sets e pontuação). Devolve o id da
/// partida criada.
Future<String?> showMatchSetup(
  BuildContext context,
  Pelada pelada, {
  String? teamAId,
  String? teamBId,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => BlocProvider.value(
    value: context.read<VolleyCubit>(),
    child: _MatchSetup(
      peladaId: pelada.id,
      teamAId: teamAId,
      teamBId: teamBId,
    ),
  ),
);

class _MatchSetup extends StatefulWidget {
  final String peladaId;
  final String? teamAId, teamBId;
  const _MatchSetup({required this.peladaId, this.teamAId, this.teamBId});

  @override
  State<_MatchSetup> createState() => _MatchSetupState();
}

class _MatchSetupState extends State<_MatchSetup> {
  late final Pelada _pelada =
      context.read<VolleyCubit>().state.pelada(widget.peladaId)!;

  late String? _a = widget.teamAId ?? _pelada.teams.firstOrNull?.id;
  late String? _b =
      widget.teamBId ??
      _pelada.teams.where((t) => t.id != _a).firstOrNull?.id;
  late MatchConfig _config = _pelada.config;
  late String? _serve = _a;

  void _start() {
    if (_a == null || _b == null || _a == _b) return;
    final match = context.read<VolleyCubit>().startMatch(
      _pelada.id,
      teamAId: _a!,
      teamBId: _b!,
      config: _config,
      firstServe: _serve ?? _a,
    );
    Navigator.pop(context, match?.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final teams = _pelada.teams;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Nova partida',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              _TeamPicker(
                label: 'Time 1',
                teams: teams,
                selected: _a,
                disabled: _b,
                onChanged: (v) => setState(() {
                  _a = v;
                  if (_serve != _b) _serve = v;
                }),
              ),
              const SizedBox(height: 10),
              _TeamPicker(
                label: 'Time 2',
                teams: teams,
                selected: _b,
                disabled: _a,
                onChanged: (v) => setState(() => _b = v),
              ),
              const SizedBox(height: 18),
              Text('Sets', style: TextStyle(color: p.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in const [1, 3, 5])
                    ChoiceChip(
                      label: Text(n == 1 ? 'Set único' : 'Melhor de $n'),
                      selected: _config.sets == n,
                      onSelected: (_) =>
                          setState(() => _config = _config.copyWith(sets: n)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Pontos por set', style: TextStyle(color: p.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final n in const [12, 15, 18, 21, 25])
                    ChoiceChip(
                      label: Text('$n'),
                      selected: _config.pointsPerSet == n,
                      onSelected: (_) => setState(
                        () => _config = _config.copyWith(pointsPerSet: n),
                      ),
                    ),
                ],
              ),
              if (_config.sets > 1) ...[
                const SizedBox(height: 16),
                Text('Pontos no set decisivo', style: TextStyle(color: p.muted)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final n in const [11, 15, 21])
                      ChoiceChip(
                        label: Text('$n'),
                        selected: _config.decisivePoints == n,
                        onSelected: (_) => setState(
                          () => _config = _config.copyWith(decisivePoints: n),
                        ),
                      ),
                  ],
                ),
              ],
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
                      selected: _config.rule == r,
                      onSelected: (_) =>
                          setState(() => _config = _config.copyWith(rule: r)),
                    ),
                ],
              ),
              if (_config.rule == SetEndRule.cappedAdvantage) ...[
                const SizedBox(height: 10),
                Text(
                  'Teto: ${_config.cap} pontos.',
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
                Slider(
                  value: _config.cap.toDouble(),
                  min: (_config.pointsPerSet + 1).toDouble(),
                  max: (_config.pointsPerSet + 10).toDouble(),
                  divisions: 9,
                  label: '${_config.cap}',
                  onChanged: (v) => setState(
                    () => _config = _config.copyWith(cap: v.round()),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              SwitchListTile(
                value: _config.autoEndSet,
                onChanged: (v) =>
                    setState(() => _config = _config.copyWith(autoEndSet: v)),
                contentPadding: EdgeInsets.zero,
                title: const Text('Encerrar o set sozinho'),
                subtitle: Text(
                  _config.autoEndSet
                      ? 'Ao bater a pontuação, o set fecha na hora.'
                      : 'Ao bater a pontuação, o app pede confirmação.',
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ),
              if (_a != null && _b != null) ...[
                const SizedBox(height: 6),
                Text('Quem saca primeiro', style: TextStyle(color: p.muted)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final id in [_a!, _b!])
                      ChoiceChip(
                        label: Text(_pelada.teamName(id)),
                        selected: _serve == id,
                        onSelected: (_) => setState(() => _serve = id),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _a == null || _b == null || _a == _b ? null : _start,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Começar partida'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamPicker extends StatelessWidget {
  final String label;
  final List<VolleyTeam> teams;
  final String? selected, disabled;
  final ValueChanged<String> onChanged;

  const _TeamPicker({
    required this.label,
    required this.teams,
    required this.selected,
    required this.disabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: p.muted)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in teams)
              ChoiceChip(
                label: Text(t.name),
                selected: selected == t.id,
                onSelected: t.id == disabled ? null : (_) => onChanged(t.id),
              ),
          ],
        ),
      ],
    );
  }
}

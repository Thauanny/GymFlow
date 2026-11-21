import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/run_format.dart';
import '../../../models/run.dart';
import '../../../state/runs_cubit.dart';
import '../../widgets/toast.dart';
import 'route_map.dart';
import 'run_history.dart' show RunEventsList;

/// Registra uma corrida: distância, tempo, data e tipo. Também é a tela de
/// "salvar" depois de uma corrida por cronômetro ou GPS (campos já preenchidos).
Future<bool> showRunSheet(
  BuildContext context, {
  double? km,
  int? seconds,
  String source = 'manual',
  List<RoutePoint> route = const [],
  List<int> splits = const [],
  List<RunEvent> events = const [],
  int? planSession,
  String type = 'easy',
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _RunSheet(
      km: km,
      seconds: seconds,
      source: source,
      route: route,
      splits: splits,
      events: events,
      planSession: planSession,
      type: type,
    ),
  );
  return saved ?? false;
}

class _RunSheet extends StatefulWidget {
  final double? km;
  final int? seconds;
  final String source, type;
  final List<RoutePoint> route;
  final List<int> splits;
  final List<RunEvent> events;
  final int? planSession;
  const _RunSheet({
    required this.km,
    required this.seconds,
    required this.source,
    required this.route,
    required this.splits,
    required this.events,
    required this.planSession,
    required this.type,
  });

  @override
  State<_RunSheet> createState() => _RunSheetState();
}

class _RunSheetState extends State<_RunSheet> {
  late final _km = TextEditingController(
    text: widget.km == null || widget.km! <= 0 ? '' : formatKm(widget.km!),
  );
  late final _time = TextEditingController(
    text: widget.seconds == null ? '' : formatRunTime(widget.seconds!),
  );
  final _notes = TextEditingController();
  late String _type = widget.type;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _km.dispose();
    _time.dispose();
    _notes.dispose();
    super.dispose();
  }

  double? get _kmValue => parseKm(_km.text);
  int? get _secValue => parseDuration(_time.text);

  double? get _pace {
    final k = _kmValue, s = _secValue;
    return k == null || s == null ? null : s / k;
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _date = d);
  }

  void _save() {
    final km = _kmValue, sec = _secValue;
    if (km == null || sec == null) {
      showToast(context, 'Informe a distância (km) e o tempo.', error: true);
      return;
    }
    final now = DateTime.now();
    // hoje: usa a hora de agora; outro dia: meio-dia
    final date = dateOnly(_date) == dateOnly(now)
        ? now
        : DateTime(_date.year, _date.month, _date.day, 12);
    context.read<RunsCubit>().add(
      RunEntry(
        id: '${now.microsecondsSinceEpoch}',
        date: date,
        km: km,
        seconds: sec,
        type: _type,
        source: widget.source,
        notes: _notes.text.trim(),
        route: widget.route,
        // parciais só valem se a distância medida não foi trocada à mão
        splits: (km - (widget.km ?? -1)).abs() < .01 ? widget.splits : const [],
        events: widget.events,
      ),
      planSession: widget.planSession,
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.source == 'manual'
                    ? 'Registrar corrida'
                    : 'Salvar corrida',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              if (widget.route.length > 1) ...[
                RouteMap(widget.route, height: 170),
                const SizedBox(height: 14),
              ],
              if (widget.events.isNotEmpty) ...[
                RunEventsList(widget.events),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _km,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Distância (km)',
                        hintText: '5,2',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _time,
                      onChanged: (_) => setState(() {}),
                      keyboardType: TextInputType.datetime,
                      decoration: const InputDecoration(
                        labelText: 'Tempo',
                        hintText: '28:45 ou 45',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                _pace == null
                    ? 'Digite o tempo como min:s (28:45), h:min:s ou só minutos.'
                    : 'Ritmo médio: ${formatPace(_pace)} /km',
                style: TextStyle(
                  color: _pace == null ? p.muted : p.text,
                  fontWeight: _pace == null ? FontWeight.w400 : FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in runTypes.entries)
                    ChoiceChip(
                      label: Text(t.value),
                      selected: _type == t.key,
                      onSelected: (_) => setState(() => _type = t.key),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded),
                label: Text('Data: ${formatDate(_date)}'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                maxLength: 140,
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                ),
              ),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Salvar corrida'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

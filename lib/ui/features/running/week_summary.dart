import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/run_format.dart';
import '../../../state/runs_cubit.dart';
import '../../widgets/app_card.dart';

/// "Esta semana": quilômetros, tempo, ritmo e as últimas 4 semanas em barras.
class WeekSummary extends StatelessWidget {
  final RunsState state;
  const WeekSummary(this.state, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final week = state.inWeek(DateTime.now());
    final km = state.weekKm;
    final secs = state.weekSeconds;
    final pace = km > 0 && secs > 0 ? secs / km : null;
    Widget stat(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: AppText.display(26)),
          Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
        ],
      ),
    );
    return AppCard(
      color: p.softTints[0],
      borderColor: Colors.transparent,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ESTA SEMANA', style: AppText.eyebrow(p.muted)),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(formatKm(km), style: AppText.display(64)),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 10),
                child: Text(
                  'km',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              const Spacer(),
              _Bars(state.weeklyKm(4)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              stat('corridas', '${week.length}'),
              stat('tempo', formatRunTime(secs)),
              stat(
                'ritmo médio',
                pace == null ? '--' : '${formatPace(pace)}/km',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Quilômetros das últimas semanas (a última barra é a semana atual).
class _Bars extends StatelessWidget {
  final List<double> values;
  const _Bars(this.values);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final top = values.fold(0.0, (a, b) => b > a ? b : a);
    return Semantics(
      label:
          'Quilômetros nas últimas semanas: '
          '${values.map(formatKm).join(', ')}',
      child: SizedBox(
        height: 56,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, v) in values.indexed)
              Container(
                width: 14,
                height: top <= 0 ? 4 : 4 + 52 * (v / top),
                margin: const EdgeInsets.only(left: 6),
                decoration: BoxDecoration(
                  color: i == values.length - 1
                      ? p.text
                      : p.text.withValues(alpha: .25),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

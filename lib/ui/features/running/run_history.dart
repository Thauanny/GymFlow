import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/run_format.dart';
import '../../../domain/running/run_text.dart';
import '../../../models/labels.dart';
import '../../../models/run.dart';
import '../../../state/runs_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/pill.dart';
import '../workouts/share_sheet.dart';
import 'route_map.dart';

/// Lista das corridas, da mais recente para a mais antiga.
class RunHistory extends StatelessWidget {
  final List<RunEntry> runs;
  const RunHistory(this.runs, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (runs.isEmpty) {
      return AppCard(
        child: Text(
          'Nenhuma corrida ainda. Toque em "Iniciar corrida" para medir pelo '
          'GPS ou em "Registrar" para lançar uma que você já fez.',
          style: TextStyle(color: p.muted, height: 1.4),
        ),
      );
    }
    return Column(children: [for (final r in runs.take(30)) _RunTile(r)]);
  }
}

class _RunTile extends StatelessWidget {
  final RunEntry run;
  const _RunTile(this.run);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = run;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => showRunDetail(context, r),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: p.volt,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                r.source == 'gps'
                    ? Icons.gps_fixed_rounded
                    : Icons.directions_run_rounded,
                color: p.onVolt,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatKm(r.km)} km · ${formatRunTime(r.seconds)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    '${weekdayNames[r.date.weekday - 1]}, ${formatDate(r.date)}'
                    ' · ${formatPace(r.paceSecPerKm)} /km',
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                ],
              ),
            ),
            if (r.events.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: 'A gravação teve interrupções',
                  child: Icon(
                    Icons.report_gmailerrorred_rounded,
                    size: 18,
                    color: p.warn,
                  ),
                ),
              ),
            Pill(runTypes[r.type] ?? r.type, color: p.muted),
          ],
        ),
      ),
    );
  }
}

/// Detalhes de uma corrida: números, trajeto, compartilhar e apagar.
Future<void> showRunDetail(
  BuildContext context,
  RunEntry r,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (ctx) {
    final p = ctx.pal;
    Widget stat(String label, String value) => Expanded(
      child: Column(
        children: [
          Text(value, style: AppText.display(30)),
          Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
        ],
      ),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${runTypes[r.type] ?? r.type} · ${formatDate(r.date)}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                stat('km', formatKm(r.km)),
                stat('tempo', formatRunTime(r.seconds)),
                stat('min/km', formatPace(r.paceSecPerKm)),
              ],
            ),
            if (r.speedKmh != null) ...[
              const SizedBox(height: 6),
              Text(
                'Velocidade média: ${r.speedKmh!.toStringAsFixed(1).replaceAll('.', ',')} km/h',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ],
            if (r.route.length > 1) ...[
              const SizedBox(height: 14),
              RouteMap(r.route, height: 240),
            ],
            if (r.events.isNotEmpty) ...[
              const SizedBox(height: 12),
              RunEventsList(r.events),
            ],
            if (r.splits.isNotEmpty) ...[
              const SizedBox(height: 14),
              SplitsTable(r.splitSeconds),
            ],
            if (r.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(r.notes, style: TextStyle(color: p.muted)),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                final text = runToText(r);
                Navigator.pop(ctx);
                showShareSheet(
                  context,
                  title: 'Compartilhar corrida',
                  text: text,
                );
              },
              icon: const Icon(Icons.share_rounded),
              label: const Text('Compartilhar no WhatsApp'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                final ok = await confirmDialog(
                  ctx,
                  title: 'Apagar corrida?',
                  message: 'Essa corrida será removida do histórico.',
                  confirm: 'Apagar',
                  destructive: true,
                );
                if (!ok || !ctx.mounted) return;
                ctx.read<RunsCubit>().delete(r.id);
                Navigator.pop(ctx);
              },
              icon: Icon(Icons.delete_outline_rounded, color: p.danger),
              label: Text('Apagar', style: TextStyle(color: p.danger)),
            ),
          ],
        ),
      ),
    );
  },
);

/// Parciais por km: tempo de cada km com uma barra (o mais rápido em destaque).
class SplitsTable extends StatelessWidget {
  final List<int> seconds;
  const SplitsTable(this.seconds, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final fastest = seconds.reduce((a, b) => a < b ? a : b);
    final slowest = seconds.reduce((a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'PARCIAIS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: p.muted,
          ),
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < seconds.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(
                    'km ${i + 1}',
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, c) {
                      // mais rápido = barra maior
                      final span = (slowest - fastest).clamp(1, 1 << 30);
                      final f = slowest == fastest
                          ? 1.0
                          : .35 + .65 * (slowest - seconds[i]) / span;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 10,
                          width: c.maxWidth * f,
                          decoration: BoxDecoration(
                            color: seconds[i] == fastest
                                ? p.volt
                                : p.muted.withValues(alpha: .3),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${formatPace(seconds[i].toDouble())} /km',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// O que atrapalhou a gravação (GPS parado, sem internet), em linguagem simples.
class RunEventsList extends StatelessWidget {
  final List<RunEvent> events;
  const RunEventsList(this.events, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.warn.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'OCORRÊNCIAS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: p.warn,
            ),
          ),
          for (final e in events)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    e.kind == RunEvent.offline
                        ? Icons.wifi_off_rounded
                        : Icons.gps_off_rounded,
                    size: 16,
                    color: p.warn,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      runEventText(e),
                      style: const TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

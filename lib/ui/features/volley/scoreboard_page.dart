import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../data/run/device.dart' as device;
import '../../../domain/volley/volley_rules.dart';
import '../../../models/volley.dart';
import '../../../state/volley_cubit.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/toast.dart';
import 'volley_bits.dart';

/// Etapa 5: marcar o placar. Botões grandes, tela sempre ligada e paisagem.
/// O placar é gravado ponto a ponto: se o app fechar, volta de onde parou.
Future<void> openScoreboard(
  BuildContext context,
  String peladaId,
  String matchId, {
  bool replace = false,
}) {
  final route = MaterialPageRoute<void>(
    builder: (_) => ScoreboardPage(peladaId: peladaId, matchId: matchId),
  );
  final nav = Navigator.of(context);
  return replace ? nav.pushReplacement(route) : nav.push(route);
}

class ScoreboardPage extends StatefulWidget {
  final String peladaId, matchId;
  const ScoreboardPage({
    required this.peladaId,
    required this.matchId,
    super.key,
  });

  @override
  State<ScoreboardPage> createState() => _ScoreboardPageState();
}

class _ScoreboardPageState extends State<ScoreboardPage> {
  /// Inverte os lados na tela quando os times trocam de lado na quadra.
  bool _flipped = false;

  /// Último total de pontos em que o aviso de troca de lado já tocou.
  int _warned = -1;

  @override
  void initState() {
    super.initState();
    device.keepAwake(true);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
  }

  @override
  void dispose() {
    device.keepAwake(false);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<VolleyCubit>();
    final pelada = cubit.state.pelada(widget.peladaId);
    final match = pelada?.matches
        .where((m) => m.id == widget.matchId)
        .firstOrNull;
    if (pelada == null || match == null) {
      return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    }
    final set = match.openSet ?? match.sets.lastOrNull;
    final a = set?.scoreOf(match.teamAId) ?? 0;
    final b = set?.scoreOf(match.teamBId) ?? 0;
    final number = set?.number ?? 1;
    final target = match.config.targetFor(number);
    final every = VolleyRules.switchEveryFor(match.config, number);
    final switchNow =
        match.isLive && VolleyRules.switchesSidesAt(a + b, every: every);
    _ringOnSwitch(switchNow, a + b);
    final setOver =
        match.isLive &&
        VolleyRules.setIsOver(
          a,
          b,
          target: target,
          rule: match.config.rule,
          cap: match.config.cap,
        );
    final left = _flipped ? match.teamBId : match.teamAId;
    final right = _flipped ? match.teamAId : match.teamBId;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              pelada: pelada,
              match: match,
              onUndo: () => context.read<VolleyCubit>().undoPoint(
                widget.peladaId,
                widget.matchId,
              ),
              onFlip: () => setState(() => _flipped = !_flipped),
              onEnd: () => _endEarly(context, pelada, match),
            ),
            if (switchNow) const _SwitchBanner(),
            if (setOver && !match.config.autoEndSet)
              _ConfirmSetBar(
                label: 'Encerrar set $number: $a x $b',
                onPressed: () => context.read<VolleyCubit>().confirmSet(
                  widget.peladaId,
                  widget.matchId,
                ),
              ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _SideButton(
                      pelada: pelada,
                      match: match,
                      teamId: left,
                      score: left == match.teamAId ? a : b,
                      serving: VolleyRules.serving(
                            set ?? const VolleySet(number: 1),
                            firstServe: match.firstServe,
                          ) ==
                          left,
                      index: pelada.teams.indexWhere((t) => t.id == left),
                      enabled: match.isLive,
                      onPoint: () => _point(left),
                    ),
                  ),
                  Container(width: 1, color: context.pal.border),
                  Expanded(
                    child: _SideButton(
                      pelada: pelada,
                      match: match,
                      teamId: right,
                      score: right == match.teamAId ? a : b,
                      serving: VolleyRules.serving(
                            set ?? const VolleySet(number: 1),
                            firstServe: match.firstServe,
                          ) ==
                          right,
                      index: pelada.teams.indexWhere((t) => t.id == right),
                      enabled: match.isLive,
                      onPoint: () => _point(right),
                    ),
                  ),
                ],
              ),
            ),
            _Footer(pelada: pelada, match: match, set: set),
            if (!match.isLive) _ResultBar(pelada: pelada, match: match),
          ],
        ),
      ),
    );
  }

  void _point(String teamId) {
    context.read<VolleyCubit>().addPoint(
      widget.peladaId,
      widget.matchId,
      teamId,
    );
    device.vibrate(const [20]);
  }

  /// Bipe e vibração uma única vez quando chega a hora de trocar de lado.
  void _ringOnSwitch(bool switchNow, int total) {
    if (!switchNow) {
      if (_warned > total) _warned = -1; // desfez pontos: pode avisar de novo
      return;
    }
    if (_warned == total) return;
    _warned = total;
    device.beep(count: 2);
    device.vibrate(const [120, 80, 120]);
  }

  Future<void> _endEarly(
    BuildContext context,
    Pelada pelada,
    VolleyMatch match,
  ) async {
    final cubit = context.read<VolleyCubit>();
    final leader = VolleyRules.leader(match);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Encerrar antes do fim',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text('O que fazer com esta partida?'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.gavel_rounded),
              title: const Text('Salvar como W.O.'),
              subtitle: const Text('Um time desistiu; você escolhe o vencedor'),
              onTap: () => Navigator.pop(ctx, 'wo'),
            ),
            ListTile(
              leading: const Icon(Icons.emoji_events_rounded),
              enabled: leader != null,
              title: const Text('Vitória de quem lidera'),
              subtitle: Text(
                leader == null
                    ? 'Está empatado: não dá para apontar um líder'
                    : pelada.teamName(leader),
              ),
              onTap: leader == null ? null : () => Navigator.pop(ctx, 'leader'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Descartar partida'),
              subtitle: const Text('Não conta no ranking do dia'),
              onTap: () => Navigator.pop(ctx, 'discard'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'wo':
        final winner = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Quem ganhou no W.O.?'),
            children: [
              for (final id in [match.teamAId, match.teamBId])
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, id),
                  child: Text(pelada.teamName(id)),
                ),
            ],
          ),
        );
        if (winner == null) return;
        cubit.endMatchEarly(
          widget.peladaId,
          widget.matchId,
          EndEarly.wo,
          winnerTeamId: winner,
        );
      case 'leader':
        cubit.endMatchEarly(widget.peladaId, widget.matchId, EndEarly.leader);
      case 'discard':
        if (!context.mounted) return;
        final ok = await confirmDialog(
          context,
          title: 'Descartar a partida?',
          message: 'O placar desta partida será apagado.',
          confirm: 'Descartar',
          destructive: true,
        );
        if (!ok) return;
        cubit.endMatchEarly(widget.peladaId, widget.matchId, EndEarly.discard);
        if (context.mounted) Navigator.pop(context);
    }
  }
}

class _TopBar extends StatelessWidget {
  final Pelada pelada;
  final VolleyMatch match;
  final VoidCallback onUndo, onFlip, onEnd;

  const _TopBar({
    required this.pelada,
    required this.match,
    required this.onUndo,
    required this.onFlip,
    required this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final number = match.openSet?.number ?? match.sets.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Voltar',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  match.config.sets == 1
                      ? 'Set único · até ${match.config.targetFor(1)}'
                      : 'Set $number de ${match.config.sets} · '
                            'sets ${match.setScore}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  match.config.rule.label,
                  style: TextStyle(color: p.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Desfazer ponto',
            icon: const Icon(Icons.undo_rounded),
            onPressed: onUndo,
          ),
          IconButton(
            tooltip: 'Inverter os lados na tela',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: onFlip,
          ),
          if (match.isLive)
            IconButton(
              tooltip: 'Encerrar antes do fim',
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: onEnd,
            ),
        ],
      ),
    );
  }
}

/// Metade da tela de um time: toque em qualquer lugar marca o ponto.
class _SideButton extends StatelessWidget {
  final Pelada pelada;
  final VolleyMatch match;
  final String teamId;
  final int score, index;
  final bool serving, enabled;
  final VoidCallback onPoint;

  const _SideButton({
    required this.pelada,
    required this.match,
    required this.teamId,
    required this.score,
    required this.index,
    required this.serving,
    required this.enabled,
    required this.onPoint,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final color = teamColor(context, index < 0 ? 0 : index);
    final sets = match.setsWonBy(teamId);
    return Material(
      color: color.withValues(alpha: p.isDark ? .10 : .14),
      child: InkWell(
        onTap: enabled ? onPoint : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (serving) ...[
                    Icon(
                      Icons.sports_volleyball_rounded,
                      size: 16,
                      color: p.text,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      pelada.teamName(teamId).toUpperCase(),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.display(22),
                    ),
                  ),
                ],
              ),
              if (serving)
                Text(
                  'SAQUE',
                  style: AppText.eyebrow(p.muted).copyWith(fontSize: 10),
                ),
              Expanded(
                child: FittedBox(
                  child: Text('$score', style: AppText.display(200)),
                ),
              ),
              if (match.config.sets > 1)
                Text(
                  '$sets ${sets == 1 ? 'set' : 'sets'}',
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w700),
                )
              else if (enabled)
                Text(
                  'toque para marcar',
                  style: TextStyle(color: p.muted, fontSize: 11.5),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchBanner extends StatelessWidget {
  const _SwitchBanner();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: double.infinity,
      color: p.warn.withValues(alpha: .18),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.sync_alt_rounded, size: 18, color: p.warn),
          const SizedBox(width: 8),
          Text(
            'Hora de trocar de lado',
            style: TextStyle(fontWeight: FontWeight.w800, color: p.warn),
          ),
        ],
      ),
    );
  }
}

class _ConfirmSetBar extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  const _ConfirmSetBar({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.check_rounded),
          label: Text(label),
        ),
      ),
    );
  }
}

/// Rodapé: parciais dos sets e o que falta para fechar.
class _Footer extends StatelessWidget {
  final Pelada pelada;
  final VolleyMatch match;
  final VolleySet? set;

  const _Footer({required this.pelada, required this.match, this.set});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final closed = [
      for (final s in match.sets)
        if (s.closed)
          '${s.scoreOf(match.teamAId)}x${s.scoreOf(match.teamBId)}',
    ];
    final a = set?.scoreOf(match.teamAId) ?? 0;
    final b = set?.scoreOf(match.teamBId) ?? 0;
    final number = set?.number ?? 1;
    final toA = VolleyRules.pointsToClose(
      a,
      b,
      target: match.config.targetFor(number),
      rule: match.config.rule,
      cap: match.config.cap,
    );
    final toB = VolleyRules.pointsToClose(
      b,
      a,
      target: match.config.targetFor(number),
      rule: match.config.rule,
      cap: match.config.cap,
    );
    final setPoint = toA == 1 || toB == 1;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              closed.isEmpty ? '' : 'Sets: ${closed.join(' · ')}',
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
          ),
          if (match.isLive && setPoint)
            Text(
              'Ponto de set',
              style: TextStyle(color: p.highlight, fontWeight: FontWeight.w800),
            ),
        ],
      ),
    );
  }
}

/// Fim da partida: resultado e os atalhos para a próxima.
class _ResultBar extends StatelessWidget {
  final Pelada pelada;
  final VolleyMatch match;
  const _ResultBar({required this.pelada, required this.match});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final winner = match.winnerTeamId;
    final challenger = winner == null
        ? null
        : context.read<VolleyCubit>().nextChallenger(pelada.id, winner);
    return Container(
      width: double.infinity,
      color: p.card,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            winner == null
                ? 'Partida encerrada'
                : '${pelada.teamName(winner)} venceu'
                      '${match.status == MatchStatus.wo ? ' (W.O.)' : ''}',
            textAlign: TextAlign.center,
            style: AppText.display(26),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _rematch(context),
                icon: const Icon(Icons.replay_rounded, size: 18),
                label: const Text('Revanche'),
              ),
              if (challenger != null && winner != null)
                FilledButton.tonalIcon(
                  onPressed: () => _next(context, winner, challenger),
                  icon: const Icon(Icons.fast_forward_rounded, size: 18),
                  label: Text('Entra ${pelada.teamName(challenger)}'),
                ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.leaderboard_rounded, size: 18),
                label: const Text('Ver ranking'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _rematch(BuildContext context) => _start(
    context,
    match.teamAId,
    match.teamBId,
  );

  void _next(BuildContext context, String staying, String challenger) =>
      _start(context, staying, challenger);

  void _start(BuildContext context, String a, String b) {
    final cubit = context.read<VolleyCubit>();
    final next = cubit.startMatch(
      pelada.id,
      teamAId: a,
      teamBId: b,
      config: match.config,
      firstServe: a,
    );
    if (next == null) {
      showToast(context, 'Já existe uma partida em andamento.', error: true);
      return;
    }
    openScoreboard(context, pelada.id, next.id, replace: true);
  }
}

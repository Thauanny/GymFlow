import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/utils/run_format.dart';
import '../../../data/run/device.dart' as device;
import '../../../domain/running/geo.dart';
import '../../../domain/running/interval_runner.dart';
import '../../../domain/running/run_plans.dart';
import '../../../domain/running/run_text.dart';
import '../../../models/run.dart';
import '../../../state/runs_cubit.dart';
import '../../widgets/app_card.dart';
import '../../widgets/dialogs.dart';
import 'lock_overlay.dart';
import 'manual_run_sheet.dart';
import 'route_map.dart';

/// Abre a corrida: livre (cronômetro + GPS) ou uma sessão guiada do plano.
///
/// [restore]: corrida que ficou em andamento (o navegador fechou a página).
Future<void> openRunSession(
  BuildContext context, {
  PlanSession? session,
  int? sessionIndex,
  Map<String, dynamic>? restore,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => RunSessionPage(
      session: session,
      sessionIndex: sessionIndex,
      restore: restore,
    ),
  ),
);

enum _Phase { setup, running, paused, finished }

class RunSessionPage extends StatefulWidget {
  final PlanSession? session;
  final int? sessionIndex;

  /// Relógio (trocável nos testes).
  final DateTime Function()? clock;
  final bool? useGps;

  /// Estado salvo de uma corrida interrompida (ver `_persist`).
  final Map<String, dynamic>? restore;

  const RunSessionPage({
    this.session,
    this.sessionIndex,
    this.useGps,
    this.clock,
    this.restore,
    super.key,
  });

  @override
  State<RunSessionPage> createState() => _RunSessionPageState();
}

class _RunSessionPageState extends State<RunSessionPage> {
  _Phase _phase = _Phase.setup;
  late bool _gps = widget.useGps ?? device.geolocationSupported;
  Duration _acc = Duration.zero;
  DateTime? _since;
  Timer? _timer;
  StreamSubscription<GeoFix>? _sub;
  var _tracker = RunTracker();
  String? _gpsError;
  bool _hasFix = false;
  bool _locked = false;
  bool _awake = true;
  int _lastSegment = 0;
  final _samples = <(int, double)>[]; // (ms, metros) para o ritmo atual

  /// Tempo acumulado (s) ao completar cada km.
  final _splits = <int>[];

  /// Distância (m) e tempo (s) na última leitura aceita (para a parcial).
  (double, int) _lastDist = (0, 0);
  DateTime? _lastSaved;

  /// Aviso de que o GPS ficou parado (tela apagada / app em segundo plano).
  String? _gapNotice;

  /// Última leitura do GPS, mesmo imprecisa (o mapa centraliza nela).
  GeoFix? _lastFix;

  /// O que atrapalhou a gravação (vai para o histórico da corrida).
  final _events = <RunEvent>[];

  /// Desde quando (s do cronômetro) está sem internet.
  int? _offlineSince;

  RunsCubit? get _runs {
    try {
      return context.read<RunsCubit>();
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    final r = widget.restore;
    if (r != null) _restoreFrom(r);
  }

  /// Volta para a corrida salva: o relógio continua de onde estava (se estava
  /// correndo, o tempo fora também conta) e o GPS recomeça.
  void _restoreFrom(Map<String, dynamic> r) {
    _acc = Duration(milliseconds: (r['acc'] as int?) ?? 0);
    final since = r['since'] as int?;
    _since = since == null ? null : DateTime.fromMillisecondsSinceEpoch(since);
    _gps = r['gps'] == true && device.geolocationSupported;
    _tracker = RunTracker.fromJson(
      Map<String, dynamic>.from((r['tr'] as Map?) ?? const {}),
    );
    _splits.addAll([for (final x in (r['sp'] as List? ?? const [])) x as int]);
    _events.addAll([
      for (final e in (r['ev'] as List? ?? const []))
        RunEvent.fromJson(Map<String, dynamic>.from(e as Map)),
    ]);
    _hasFix = _tracker.points.isNotEmpty;
    _phase = _since == null ? _Phase.paused : _Phase.running;
    _lastDist = (_tracker.distanceM, _elapsed);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    device.keepAwake(true).then((ok) {
      if (mounted) setState(() => _awake = ok);
    });
    if (_gps) _listenGps();
  }

  /// Grava o estado da corrida (a cada ~5 s e nas mudanças).
  void _persist() {
    _runs?.saveLive({
      'v': 1,
      'acc': _acc.inMilliseconds,
      'since': ?_since?.millisecondsSinceEpoch,
      'gps': _gps,
      'si': ?widget.sessionIndex,
      'tr': _tracker.toJson(),
      'sp': _splits,
      'ev': [for (final e in _events) e.toJson()],
      'saved': _now().millisecondsSinceEpoch,
    });
    _lastSaved = _now();
  }

  void _listenGps() {
    _sub = device
        .watchPosition(onError: (e) => setState(() => _gpsError = e))
        .listen(_onFix);
  }

  DateTime _now() => (widget.clock ?? DateTime.now)();

  IntervalRunner? get _runner =>
      widget.session == null ? null : IntervalRunner(widget.session!.segments);

  int get _elapsed {
    var d = _acc;
    final s = _since;
    if (s != null) d += _now().difference(s);
    return d.inSeconds;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sub?.cancel();
    device.keepAwake(false);
    super.dispose();
  }

  void _start() {
    device.beep(); // o primeiro som precisa nascer de um toque
    device.keepAwake(true).then((ok) {
      if (mounted) setState(() => _awake = ok);
    });
    HapticFeedback.mediumImpact();
    _since = _now();
    _phase = _Phase.running;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    if (_gps) _listenGps();
    _persist();
    setState(() {});
  }

  void _onFix(GeoFix f) {
    if (!mounted) return;
    setState(() {
      _hasFix = true;
      _lastFix = f;
    });
    if (_phase != _Phase.running) return;
    if (_tracker.add(f)) {
      final gap = _tracker.lastGap;
      if (gap != null) {
        _tracker.lastGap = null;
        _samples.clear(); // o ritmo "agora" não vale através do buraco
        final secs = (gap.$1 / 1000).round();
        _events.add(
          RunEvent(
            RunEvent.gpsGap,
            (_elapsed - secs).clamp(0, 1 << 30),
            secs,
            meters: gap.$2,
          ),
        );
        _persist();
        final min = (gap.$1 / 60000).round();
        _gapNotice =
            'O GPS ficou parado ${min < 1 ? 'alguns segundos' : '$min min'} '
            '(tela apagada?). '
            '${gap.$2 > 0 ? 'Esse trecho entrou em linha reta.' : 'Esse trecho ficou fora da distância.'}';
      }
      final now = (_tracker.distanceM, _elapsed);
      for (final split in newSplits(_splits, _lastDist, now)) {
        _splits.add(split);
        _announceSplit();
      }
      _lastDist = now;
      _samples.add((f.timeMs, _tracker.distanceM));
      _samples.removeWhere((s) => f.timeMs - s.$1 > 30000);
    }
  }

  /// Sem internet o GPS continua, mas o mapa não baixa as ruas: registra o
  /// período para o histórico explicar.
  void _trackOnline() {
    final online = device.isOnline;
    if (!online && _offlineSince == null) {
      _offlineSince = _elapsed;
    } else if (online && _offlineSince != null) {
      _closeOffline();
    }
  }

  void _closeOffline() {
    final since = _offlineSince;
    if (since == null) return;
    _offlineSince = null;
    final secs = _elapsed - since;
    // piscadas de rede de poucos segundos não interessam
    if (secs >= 10) _events.add(RunEvent(RunEvent.offline, since, secs));
  }

  /// Completou um km: fala o ritmo daquele km e vibra.
  void _announceSplit() {
    final k = _splits.length;
    final secs = _splits[k - 1] - (k > 1 ? _splits[k - 2] : 0);
    device.speak(splitSpeech(k, secs));
    device.vibrate([200, 100, 200]);
    HapticFeedback.mediumImpact();
    _persist();
  }

  void _tick() {
    if (_phase != _Phase.running || !mounted) return;
    _trackOnline();
    final saved = _lastSaved;
    if (saved == null || _now().difference(saved).inSeconds >= 5) _persist();
    final runner = _runner;
    if (runner != null) {
      final pos = runner.at(_elapsed);
      if (pos.finished) {
        device.beep(count: 3);
        device.vibrate([300, 150, 300, 150, 600]);
        _finish();
        return;
      }
      if (pos.index != _lastSegment) {
        _lastSegment = pos.index;
        final run = runner.segments[pos.index].kind == SegmentKind.run;
        device.beep(count: run ? 2 : 1);
        device.vibrate(run ? [200, 100, 200] : [400]);
        HapticFeedback.heavyImpact();
      }
    }
    setState(() {});
  }

  void _pause() {
    _acc += _now().difference(_since!);
    _since = null;
    _tracker.pause();
    _samples.clear();
    setState(() => _phase = _Phase.paused);
    _persist();
  }

  void _resume() {
    _since = _now();
    setState(() => _phase = _Phase.running);
    _persist();
  }

  Future<void> _finish() async {
    if (_phase == _Phase.finished) return;
    if (_since != null) _acc += _now().difference(_since!);
    _since = null;
    _timer?.cancel();
    await _sub?.cancel();
    device.keepAwake(false);
    _closeOffline();
    // se o navegador fechar com a tela de salvar aberta, volta pausada
    _persist();
    setState(() => _phase = _Phase.finished);
    var saved = false;
    while (!saved) {
      if (!mounted) return;
      final km = _tracker.km;
      saved = await showRunSheet(
        context,
        km: _gps && km >= .05 ? km : null,
        seconds: _acc.inSeconds,
        source: _gps && km >= .05 ? 'gps' : 'timer',
        route: _tracker.simplified(),
        splits: List.of(_splits),
        events: List.of(_events),
        planSession: widget.sessionIndex,
        type: widget.session == null ? 'easy' : 'interval',
      );
      if (saved) break;
      if (!mounted) return;
      final discard = await confirmDialog(
        context,
        title: 'Descartar esta corrida?',
        message: 'Ela ainda não foi salva e não dá para recuperar depois.',
        confirm: 'Descartar',
        destructive: true,
      );
      if (discard) break;
    }
    _runs?.clearLive();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmExit() async {
    final leave = await confirmDialog(
      context,
      title: 'Sair da corrida?',
      message: 'O que foi medido até agora será descartado.',
      confirm: 'Sair',
      destructive: true,
    );
    if (!leave) return;
    _runs?.clearLive();
    if (mounted) Navigator.of(context).pop();
  }

  double? get _currentPace {
    if (_samples.length < 2) return null;
    final dt = (_samples.last.$1 - _samples.first.$1) / 1000;
    final dd = (_samples.last.$2 - _samples.first.$2) / 1000;
    return dd < .02 || dt <= 0 ? null : dt / dd;
  }

  @override
  Widget build(BuildContext context) {
    final inProgress = _phase == _Phase.running || _phase == _Phase.paused;
    return PopScope(
      canPop: !inProgress,
      onPopInvokedWithResult: (didPop, _) {
        // travada: o "voltar" também fica sem efeito
        if (!didPop && !_locked) _confirmExit();
      },
      child: Scaffold(
        appBar: _locked
            ? null
            : AppBar(
                title: Text(widget.session?.title ?? 'Corrida livre'),
                actions: [
                  if (inProgress)
                    IconButton(
                      tooltip: 'Travar tela',
                      icon: const Icon(Icons.lock_outline_rounded),
                      onPressed: () => setState(() => _locked = true),
                    ),
                ],
              ),
        body: Stack(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: _phase == _Phase.setup
                    ? _setup(context)
                    : _live(context),
              ),
            ),
            if (_locked && inProgress)
              LockOverlay(
                onUnlock: () => setState(() => _locked = false),
                info: _lockedInfo(),
              ),
          ],
        ),
      ),
    );
  }

  /// O que continua à vista com a tela travada.
  List<Widget> _lockedInfo() {
    final runner = _runner;
    final elapsed = _elapsed;
    final pos = runner?.at(elapsed);
    final seg = pos == null ? null : runner!.segments[pos.index];
    final km = _tracker.km;
    return [
      if (seg != null) ...[
        Text(seg.label.toUpperCase()),
        Text(
          formatRunTime(pos!.remaining),
          style: AppText.display(96, color: Colors.white),
        ),
        const SizedBox(height: 12),
      ],
      Text(
        formatRunTime(elapsed),
        style: AppText.display(seg == null ? 96 : 44, color: Colors.white70),
      ),
      if (_gps && _hasFix) Text('${formatKm(km)} km'),
      if (_phase == _Phase.paused) const Text('PAUSADO'),
    ];
  }

  Widget _setup(BuildContext context) {
    final p = context.pal;
    final s = widget.session;
    return ListView(
      children: [
        if (s != null) ...[
          Text(
            'Semana ${s.week} · treino ${s.number}',
            style: AppText.display(34),
          ),
          Text(
            '${s.minutes} minutos no total',
            style: TextStyle(color: p.muted),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in describeSegments(s.segments))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text('• $line'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'O app avisa com som e vibração a hora de correr e de caminhar.',
            style: TextStyle(fontSize: 13, color: p.muted),
          ),
        ] else
          Text(
            'Cronômetro livre: corra no seu ritmo e toque em finalizar no fim.',
            style: TextStyle(color: p.muted, height: 1.4),
          ),
        const SizedBox(height: 16),
        AppCard(
          padding: EdgeInsets.zero,
          child: SwitchListTile(
            value: _gps,
            onChanged: device.geolocationSupported
                ? (v) => setState(() => _gps = v)
                : null,
            secondary: const Icon(Icons.gps_fixed_rounded),
            title: const Text(
              'Medir distância pelo GPS',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              device.geolocationSupported
                  ? 'Deixe a tela ligada e o GymFlow aberto: o navegador '
                        'para o GPS quando a tela apaga. O app mantém a tela '
                        'acesa sozinho.'
                  : 'Este navegador não oferece GPS. Você informa a distância '
                        'no fim.',
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _start,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Começar'),
        ),
      ],
    );
  }

  Widget _live(BuildContext context) {
    final runner = _runner;
    final elapsed = _elapsed;
    final pos = runner?.at(elapsed);
    final seg = pos == null ? null : runner!.segments[pos.index];
    final isRun = seg?.kind == SegmentKind.run;
    final km = _tracker.km;
    final avgPace = km >= .05 && elapsed > 0 ? elapsed / km : null;
    return LayoutBuilder(
      builder: (context, c) => _liveColumn(
        context,
        // celular baixo (ex.: 320×568): números menores para tudo caber
        compact: c.maxHeight < 620,
        seg: seg,
        pos: pos,
        runner: runner,
        isRun: isRun,
        elapsed: elapsed,
        km: km,
        avgPace: avgPace,
      ),
    );
  }

  Widget _liveColumn(
    BuildContext context, {
    required bool compact,
    required Segment? seg,
    required RunnerPosition? pos,
    required IntervalRunner? runner,
    required bool isRun,
    required int elapsed,
    required double km,
    required double? avgPace,
  }) {
    final p = context.pal;
    return Column(
      children: [
        _GpsStatus(
          enabled: _gps,
          error: _gpsError,
          hasFix: _hasFix,
          paused: _phase == _Phase.paused,
          accuracy: _lastFix?.accuracy,
        ),
        if (_gapNotice != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _gapNotice!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: context.pal.warn),
            ),
          ),
        if (!_awake)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Seu navegador não conseguiu manter a tela acesa. Desative o '
              'bloqueio automático do celular durante a corrida.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: context.pal.warn),
            ),
          ),
        if (_gps)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: compact ? 6 : 12),
              child: RouteMap(
                _tracker.points,
                current: _lastFix == null
                    ? null
                    : RoutePoint(_lastFix!.lat, _lastFix!.lng),
                height: null,
                live: true,
              ),
            ),
          )
        else
          const Spacer(),
        if (seg != null)
          AppCard(
            color: isRun ? p.volt : p.cardAlt,
            borderColor: Colors.transparent,
            padding: EdgeInsets.symmetric(
              vertical: compact ? 10 : 22,
              horizontal: 20,
            ),
            child: Column(
              children: [
                Text(
                  seg.label.toUpperCase(),
                  style: AppText.display(
                    compact ? 28 : 40,
                    color: isRun ? p.onVolt : p.text,
                  ),
                ),
                Text(
                  formatRunTime(pos!.remaining),
                  style: AppText.display(
                    compact ? 52 : 76,
                    color: isRun ? p.onVolt : p.text,
                  ),
                ),
                if (pos.index + 1 < runner!.segments.length)
                  Text(
                    'Depois: ${runner.segments[pos.index + 1].label.toLowerCase()} '
                    '(${formatRunTime(runner.segments[pos.index + 1].seconds)})',
                    style: TextStyle(
                      color: (isRun ? p.onVolt : p.muted).withValues(alpha: .8),
                    ),
                  ),
              ],
            ),
          ),
        SizedBox(height: compact ? 8 : 16),
        Text(
          formatRunTime(elapsed),
          style: AppText.display(
            seg == null
                ? (_gps ? (compact ? 56 : 72) : (compact ? 80 : 110))
                : (compact ? 40 : 56),
          ),
        ),
        Text('tempo total', style: TextStyle(color: p.muted)),
        _gps ? const SizedBox(height: 12) : const Spacer(),
        if (_gps)
          Row(
            children: [
              _Metric('km', _hasFix ? formatKm(km) : '--', compact: compact),
              _Metric(
                'ritmo agora',
                formatPace(_currentPace),
                compact: compact,
              ),
              _Metric('ritmo médio', formatPace(avgPace), compact: compact),
            ],
          ),
        if (_splits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Km ${_splits.length}: ${formatPace((_splits.last - (_splits.length > 1 ? _splits[_splits.length - 2] : 0)).toDouble())} /km',
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
          ),
        SizedBox(height: compact ? 10 : 20),
        Row(
          children: [
            Expanded(
              child: _phase == _Phase.running
                  ? FilledButton.icon(
                      onPressed: _pause,
                      icon: const Icon(Icons.pause_rounded),
                      label: const Text('Pausar'),
                    )
                  : FilledButton.icon(
                      onPressed: _resume,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Continuar'),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _finish,
                icon: const Icon(Icons.flag_rounded),
                label: const Text('Finalizar'),
              ),
            ),
          ],
        ),
        // no compacto, o cadeado fica só na barra do topo
        if (!compact) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => setState(() => _locked = true),
            icon: const Icon(Icons.lock_outline_rounded),
            label: const Text('Travar tela'),
          ),
        ],
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  final String label, value;
  final bool compact;
  const _Metric(this.label, this.value, {this.compact = false});

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(value, style: AppText.display(compact ? 26 : 34)),
        Text(label, style: TextStyle(fontSize: 12, color: context.pal.muted)),
      ],
    ),
  );
}

class _GpsStatus extends StatelessWidget {
  final bool enabled, hasFix, paused;
  final String? error;
  final double? accuracy;
  const _GpsStatus({
    required this.enabled,
    required this.error,
    required this.hasFix,
    required this.paused,
    this.accuracy,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (text, color) = !enabled
        ? ('Sem GPS: informe a distância no fim', p.muted)
        : error == 'denied'
        ? ('GPS bloqueado: libere a localização no navegador', p.danger)
        : error != null && !hasFix
        ? ('Sem sinal de GPS por enquanto', p.warn)
        : !hasFix
        ? ('Procurando sinal de GPS...', p.warn)
        : paused
        ? ('Pausado', p.muted)
        : (accuracy ?? 0) > RunTracker.maxAccuracyM
        ? (
            'Sinal fraco (±${accuracy!.round()} m): a distância conta quando '
                'o GPS firmar',
            p.warn,
          )
        : ('GPS ativo', p.highlight);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.gps_fixed_rounded, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

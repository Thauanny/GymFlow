/// Fase de uma repetição, neutra em relação à carga: "ida" é afastar-se
/// da posição inicial e "volta" é retornar a ela. Cada perfil diz se a
/// ida é excêntrica (agachamento, flexão) ou concêntrica (rosca, remada,
/// desenvolvimento, hip thrust).
enum RepPhase {
  /// Ainda não chegou na posição inicial.
  setup,

  /// Na posição inicial (topo da flexão, em pé no agachamento, braço
  /// estendido na rosca).
  start,

  /// Afastando-se da posição inicial.
  away,

  /// Voltando para a posição inicial.
  back,
}

/// Como reconhecer uma repetição a partir de um sinal (ex.: ângulo do
/// cotovelo na flexão, ângulo do joelho no agachamento).
class RepSignalConfig {
  /// Valor do sinal que marca a posição inicial.
  final double startThreshold;

  /// true quando o sinal diminui ao sair da posição inicial (ex.: o ângulo
  /// do cotovelo diminui ao descer na flexão).
  final bool awayIsLower;

  /// Quanto o sinal precisa se afastar da posição inicial para contar.
  /// Reps curtas ainda contam: a amplitude é cobrada pelas verificações.
  final double minExcursion;

  /// Quanto o sinal precisa voltar do extremo para considerar que a
  /// pessoa começou a voltar (evita ruído no ponto de virada).
  final double reversal;

  /// Depois de voltar à posição inicial, quanto esperar o sinal parar de
  /// mudar antes de fechar a rep (para medir o travamento completo).
  final Duration settle;

  const RepSignalConfig({
    required this.startThreshold,
    this.awayIsLower = true,
    this.minExcursion = 25,
    this.reversal = 6,
    this.settle = const Duration(milliseconds: 300),
  });
}

/// Uma amostra por quadro: tempo + métricas medidas naquele quadro.
class MotionSample {
  final Duration t;
  final Map<String, double> metrics;
  const MotionSample(this.t, this.metrics);

  double operator [](String key) => metrics[key] ?? double.nan;
}

/// Os quadros de uma repetição: da posição inicial, passando pelo ponto
/// de virada, até a volta completa.
class RepData {
  final int index;
  final List<MotionSample> samples;

  /// Posição em [samples] do ponto de virada (fundo do agachamento,
  /// pico da rosca).
  final int turnIndex;

  const RepData({
    required this.index,
    required this.samples,
    required this.turnIndex,
  });

  Duration get start => samples.first.t;
  Duration get turnAt => samples[turnIndex].t;
  Duration get end => samples.last.t;

  MotionSample get first => samples.first;
  MotionSample get turn => samples[turnIndex];
  MotionSample get last => samples.last;

  double get awaySeconds => (turnAt - start).inMicroseconds / 1e6;
  double get backSeconds => (end - turnAt).inMicroseconds / 1e6;
}

/// Máquina de estados início → ida → volta → início, com histerese.
class RepCounter {
  final RepSignalConfig config;
  final String signalKey;

  RepPhase _phase = RepPhase.setup;
  final _buffer = <MotionSample>[];
  int _extremeIndex = 0;
  double _extreme = 0;
  int _count = 0;

  // rep que já voltou ao início, esperando o travamento terminar
  List<MotionSample>? _pending;
  int _pendingTurn = 0, _pendingPeak = 0;
  double _pendingMin = 0;

  RepCounter(this.config, {required this.signalKey});

  RepPhase get phase => _phase;

  /// Reps concluídas.
  int get count => _count;

  /// Distância da posição inicial: cresce ao se afastar dela.
  double _excursion(double s) => config.awayIsLower
      ? config.startThreshold - s
      : s - config.startThreshold;

  /// Processa uma amostra. Retorna a rep quando ela é concluída.
  RepData? add(MotionSample sample) {
    final s = sample[signalKey];
    if (s.isNaN) return null;
    final d = _excursion(s);
    final atStart = d <= 0;

    switch (_phase) {
      case RepPhase.setup:
        if (atStart) {
          _phase = RepPhase.start;
          _buffer
            ..clear()
            ..add(sample);
        }
        return null;

      case RepPhase.start:
        RepData? done;
        final p = _pending;
        if (p != null) {
          p.add(sample);
          if (d < _pendingMin) {
            _pendingMin = d;
            _pendingPeak = p.length - 1;
          }
          if (!atStart || sample.t - p[_pendingPeak].t >= config.settle) {
            done = _finishPending();
          }
        }
        if (atStart) {
          // guarda só o quadro mais recente do início como começo da rep
          _buffer
            ..clear()
            ..add(sample);
          return done;
        }
        _phase = RepPhase.away;
        _buffer.add(sample);
        _extreme = d;
        _extremeIndex = _buffer.length - 1;
        return done;

      case RepPhase.away:
      case RepPhase.back:
        _buffer.add(sample);
        if (d > _extreme) {
          _extreme = d;
          _extremeIndex = _buffer.length - 1;
          _phase = RepPhase.away;
        } else if (_phase == RepPhase.away && _extreme - d >= config.reversal) {
          _phase = RepPhase.back;
        }
        if (!atStart) return null;

        // voltou ao início
        final complete =
            _extreme >= config.minExcursion && _phase == RepPhase.back;
        _phase = RepPhase.start;
        if (complete) {
          _pending = List.of(_buffer);
          _pendingTurn = _extremeIndex;
          _pendingPeak = _pending!.length - 1;
          _pendingMin = d;
        }
        _buffer
          ..clear()
          ..add(sample);
        return null;
    }
  }

  /// Fecha a rep pendente (chamar no fim do vídeo / da série).
  RepData? flush() => _pending == null ? null : _finishPending();

  RepData _finishPending() {
    final p = _pending!;
    _pending = null;
    return RepData(
      index: ++_count,
      samples: List.unmodifiable(p.sublist(0, _pendingPeak + 1)),
      turnIndex: _pendingTurn,
    );
  }

  void reset() {
    _phase = RepPhase.setup;
    _buffer.clear();
    _pending = null;
    _count = 0;
  }
}

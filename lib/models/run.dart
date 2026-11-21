/// Ponto do trajeto (latitude e longitude em graus).
class RoutePoint {
  final double lat, lng;

  /// O trecho que CHEGA neste ponto não foi acompanhado pelo GPS (pausa ou
  /// tela apagada): o mapa o desenha tracejado.
  final bool gap;
  const RoutePoint(this.lat, this.lng, {this.gap = false});

  List<num> toJson() => [
    double.parse(lat.toStringAsFixed(5)),
    double.parse(lng.toStringAsFixed(5)),
    if (gap) 1,
  ];

  factory RoutePoint.fromJson(List p) => RoutePoint(
    (p[0] as num).toDouble(),
    (p[1] as num).toDouble(),
    gap: p.length > 2 && p[2] == 1,
  );
}

/// Algo que atrapalhou a gravação, para o histórico explicar o trajeto.
class RunEvent {
  /// `gps_gap`: o GPS parou (tela apagada ou outro app em primeiro plano).
  /// `offline`: sem internet (o mapa não carregou as ruas na hora).
  final String kind;

  /// Em que momento da corrida (s do cronômetro) começou e quanto durou (s).
  final int atSec, seconds;

  /// GPS parado: metros ligados em linha reta (0 = trecho fora da distância).
  final double meters;

  const RunEvent(this.kind, this.atSec, this.seconds, {this.meters = 0});

  static const gpsGap = 'gps_gap', offline = 'offline';

  Map<String, dynamic> toJson() => {
    'k': kind,
    'at': atSec,
    's': seconds,
    if (meters > 0) 'm': meters.round(),
  };

  factory RunEvent.fromJson(Map<String, dynamic> j) => RunEvent(
    j['k'] as String,
    j['at'] as int,
    j['s'] as int,
    meters: (j['m'] as num?)?.toDouble() ?? 0,
  );
}

/// Tipos de corrida (rótulo em português).
const runTypes = <String, String>{
  'easy': 'Leve',
  'long': 'Longa',
  'interval': 'Intervalado',
  'tempo': 'Ritmo forte',
  'race': 'Prova',
  'walk': 'Caminhada',
};

/// Uma corrida registrada (à mão, pelo cronômetro ou por GPS).
class RunEntry {
  final String id;
  final DateTime date;
  final double km;
  final int seconds;
  final String type, source; // source: manual | timer | gps
  final String notes;
  final List<RoutePoint> route;

  /// Tempo acumulado (s) ao completar cada km: [312, 640, ...].
  final List<int> splits;

  /// Interrupções da gravação (GPS parado, sem internet).
  final List<RunEvent> events;

  const RunEntry({
    required this.id,
    required this.date,
    required this.km,
    required this.seconds,
    this.type = 'easy',
    this.source = 'manual',
    this.notes = '',
    this.route = const [],
    this.splits = const [],
    this.events = const [],
  });

  /// Segundos de cada km (não acumulado).
  List<int> get splitSeconds => [
    for (var i = 0; i < splits.length; i++)
      splits[i] - (i == 0 ? 0 : splits[i - 1]),
  ];

  /// Segundos por quilômetro (null sem distância).
  double? get paceSecPerKm => km > 0 && seconds > 0 ? seconds / km : null;

  /// Velocidade média em km/h (null sem tempo).
  double? get speedKmh => seconds > 0 ? km / (seconds / 3600) : null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'd': date.toIso8601String(),
    'km': km,
    's': seconds,
    't': type,
    'src': source,
    if (notes.isNotEmpty) 'n': notes,
    if (route.isNotEmpty) 'r': [for (final p in route) p.toJson()],
    if (splits.isNotEmpty) 'sp': splits,
    if (events.isNotEmpty) 'ev': [for (final e in events) e.toJson()],
  };

  factory RunEntry.fromJson(Map<String, dynamic> j) => RunEntry(
    id: j['id'] as String,
    date: DateTime.parse(j['d'] as String),
    km: (j['km'] as num).toDouble(),
    seconds: j['s'] as int,
    type: (j['t'] as String?) ?? 'easy',
    source: (j['src'] as String?) ?? 'manual',
    notes: (j['n'] as String?) ?? '',
    route: [
      for (final p in (j['r'] as List? ?? const []))
        RoutePoint.fromJson(p as List),
    ],
    splits: [for (final s in (j['sp'] as List? ?? const [])) s as int],
    events: [
      for (final e in (j['ev'] as List? ?? const []))
        RunEvent.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
  );
}

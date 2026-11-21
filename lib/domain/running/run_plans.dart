import 'interval_runner.dart';

/// Uma sessão do plano (semana N, treino M).
class PlanSession {
  final int week, number;
  final String title;
  final List<Segment> segments;
  const PlanSession(this.week, this.number, this.title, this.segments);

  int get totalSeconds => segments.fold(0, (a, s) => a + s.seconds);
  int get minutes => (totalSeconds / 60).round();
}

class RunPlan {
  final String id, name, description, level;
  final List<PlanSession> sessions;
  const RunPlan(
    this.id,
    this.name,
    this.description,
    this.level,
    this.sessions,
  );

  int get weeks => sessions.isEmpty ? 0 : sessions.last.week;
}

const _w = SegmentKind.walk, _r = SegmentKind.run;

Segment _run(num min) => Segment(_r, (min * 60).round());
Segment _walk(num min) => Segment(_w, (min * 60).round());

/// Caminhada de 5 minutos antes e depois.
List<Segment> _wrap(List<Segment> body) => [
  const Segment(SegmentKind.warmup, 300),
  ...body,
  const Segment(SegmentKind.cooldown, 300),
];

List<Segment> _repeat(int n, List<Segment> block) => [
  for (var i = 0; i < n; i++) ...block,
];

PlanSession _s(int week, int n, String title, List<Segment> body) =>
    PlanSession(week, n, title, _wrap(body));

String _t(num m) => m == m.roundToDouble() ? '${m.round()} min' : '$m min';

/// "Do sofá aos 5 km": 9 semanas, 3 treinos por semana, alternando trote e
/// caminhada até correr 30 minutos seguidos.
final couchTo5k = RunPlan(
  'c25k',
  'Do sofá aos 5 km',
  'Para quem está começando: alterna trote e caminhada e chega a 30 minutos '
      'correndo sem parar em 9 semanas.',
  'Iniciante',
  [
    for (final n in [1, 2, 3])
      _s(
        1,
        n,
        '8 × (1 min trote + 1,5 min caminhada)',
        _repeat(8, [_run(1), _walk(1.5)]),
      ),
    for (final n in [1, 2, 3])
      _s(
        2,
        n,
        '6 × (1,5 min trote + 2 min caminhada)',
        _repeat(6, [_run(1.5), _walk(2)]),
      ),
    for (final n in [1, 2, 3])
      _s(
        3,
        n,
        '2 × (1,5 trote, 1,5 cam., 3 trote, 3 cam.)',
        _repeat(2, [_run(1.5), _walk(1.5), _run(3), _walk(3)]),
      ),
    for (final n in [1, 2, 3])
      _s(4, n, 'Trote 3, 5, 3 e 5 min com pausas', [
        _run(3),
        _walk(1.5),
        _run(5),
        _walk(2.5),
        _run(3),
        _walk(1.5),
        _run(5),
      ]),
    _s(5, 1, 'Trote 5 min × 3', [
      _run(5),
      _walk(3),
      _run(5),
      _walk(3),
      _run(5),
    ]),
    _s(5, 2, 'Trote 8 min × 2', [_run(8), _walk(5), _run(8)]),
    _s(5, 3, 'Trote 20 min seguidos', [_run(20)]),
    _s(6, 1, 'Trote 5, 8 e 5 min', [
      _run(5),
      _walk(3),
      _run(8),
      _walk(3),
      _run(5),
    ]),
    _s(6, 2, 'Trote 10 min × 2', [_run(10), _walk(3), _run(10)]),
    _s(6, 3, 'Trote 25 min seguidos', [_run(25)]),
    for (final n in [1, 2, 3]) _s(7, n, 'Trote 25 min seguidos', [_run(25)]),
    for (final n in [1, 2, 3]) _s(8, n, 'Trote 28 min seguidos', [_run(28)]),
    for (final n in [1, 2, 3]) _s(9, n, 'Trote 30 min seguidos', [_run(30)]),
  ],
);

/// "5 km para 10 km": 6 semanas de corridas contínuas, com um longão por semana.
final fiveTo10k = RunPlan(
  'k10',
  'De 5 km para 10 km',
  'Para quem já corre 30 minutos: dois treinos leves e um longão que cresce '
      'a cada semana até 70 minutos.',
  'Intermediário',
  [
    for (final (i, long) in [40, 45, 50, 55, 60, 70].indexed) ...[
      _s(i + 1, 1, 'Corrida leve de 30 min', [_run(30)]),
      _s(i + 1, 2, 'Corrida leve de ${[30, 35, 35, 40, 40, 45][i]} min', [
        _run([30, 35, 35, 40, 40, 45][i]),
      ]),
      _s(i + 1, 3, 'Longão de ${_t(long)}', [_run(long)]),
    ],
  ],
);

final runPlans = <RunPlan>[couchTo5k, fiveTo10k];

RunPlan? planById(String? id) => runPlans.where((p) => p.id == id).firstOrNull;

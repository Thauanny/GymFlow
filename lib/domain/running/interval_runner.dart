enum SegmentKind { warmup, run, walk, cooldown }

/// Um trecho de uma sessão: aquecer, correr, caminhar ou desacelerar.
class Segment {
  final SegmentKind kind;
  final int seconds;
  const Segment(this.kind, this.seconds);

  String get label => switch (kind) {
    SegmentKind.warmup => 'Aquecimento (caminhada)',
    SegmentKind.run => 'Corra',
    SegmentKind.walk => 'Caminhe',
    SegmentKind.cooldown => 'Desaquecimento (caminhada)',
  };
}

/// Onde a sessão está, dado o tempo decorrido.
class RunnerPosition {
  final int index; // trecho atual
  final int remaining; // segundos que faltam no trecho
  final bool finished;
  const RunnerPosition(this.index, this.remaining, this.finished);
}

/// Percorre uma lista de trechos pelo tempo (função pura, fácil de testar).
class IntervalRunner {
  final List<Segment> segments;
  const IntervalRunner(this.segments);

  int get totalSeconds => segments.fold(0, (a, s) => a + s.seconds);

  RunnerPosition at(int elapsed) {
    var left = elapsed;
    for (var i = 0; i < segments.length; i++) {
      if (left < segments[i].seconds) {
        return RunnerPosition(i, segments[i].seconds - left, false);
      }
      left -= segments[i].seconds;
    }
    return RunnerPosition(segments.length - 1, 0, true);
  }
}

String _dur(int s) {
  if (s % 60 == 0) return '${s ~/ 60} min';
  if (s < 60) return '$s s';
  return '${(s / 60).toStringAsFixed(1).replaceAll('.', ',')} min';
}

String _verb(SegmentKind k) => switch (k) {
  SegmentKind.run => 'corra',
  SegmentKind.walk => 'caminhe',
  SegmentKind.warmup => 'aquecimento',
  SegmentKind.cooldown => 'desaquecimento',
};

/// Descreve a sessão em poucas linhas, juntando blocos que se repetem
/// ("8 × (1 min corra + 1,5 min caminhe)").
List<String> describeSegments(List<Segment> segs) {
  final out = <String>[];
  var i = 0;
  while (i < segs.length) {
    var reps = 1;
    if (i + 1 < segs.length) {
      while (i + 2 * reps + 1 < segs.length &&
          segs[i + 2 * reps].kind == segs[i].kind &&
          segs[i + 2 * reps].seconds == segs[i].seconds &&
          segs[i + 2 * reps + 1].kind == segs[i + 1].kind &&
          segs[i + 2 * reps + 1].seconds == segs[i + 1].seconds) {
        reps++;
      }
    }
    if (reps >= 2) {
      out.add(
        '$reps × (${_dur(segs[i].seconds)} ${_verb(segs[i].kind)} + '
        '${_dur(segs[i + 1].seconds)} ${_verb(segs[i + 1].kind)})',
      );
      i += 2 * reps;
    } else {
      out.add('${_dur(segs[i].seconds)} ${_verb(segs[i].kind)}');
      i++;
    }
  }
  return out;
}

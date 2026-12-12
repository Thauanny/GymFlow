import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Ponto da curva: tempo (s) e valor do sinal.
typedef CurvePoint = (double t, double v);

/// Curva do sinal principal (ex.: profundidade) com o número de cada rep
/// no ponto de virada, como nas análises de vídeo de treino.
class RepCurve extends StatelessWidget {
  final List<CurvePoint> points;

  /// Tempos (s) dos pontos de virada das reps, na ordem.
  final List<double> repMarks;

  /// Inverte o eixo (ex.: ângulo do cotovelo cai ao descer).
  final bool invert;

  /// Cursor de tempo (s) na revisão de vídeo.
  final double? cursor;
  final Color line, fill, text;
  final double height;

  /// Toque/arraste na curva: tempo (s) do ponto tocado.
  final ValueChanged<double>? onSeek;

  /// Toque perto do número de uma rep: índice dela (0..n-1).
  final ValueChanged<int>? onRep;

  const RepCurve({
    required this.points,
    this.repMarks = const [],
    this.invert = true,
    this.cursor,
    this.line = const Color(0xFFC0566A),
    this.fill = const Color(0x33C0566A),
    this.text = const Color(0xFF2B2B2B),
    this.height = 56,
    this.onSeek,
    this.onRep,
    super.key,
  });

  /// Intervalo de tempo desenhado (o mesmo do pintor).
  (double, double)? get _span {
    final pts = points.where((p) => !p.$2.isNaN).toList();
    if (pts.length < 2) return null;
    final t0 = pts.first.$1;
    return (t0, math.max(pts.last.$1, t0 + 1e-3));
  }

  void _tap(double x, double width, {bool drag = false}) {
    final span = _span;
    if (span == null || width <= 0) return;
    final (t0, t1) = span;
    double xOf(double t) => (t - t0) / (t1 - t0) * width;
    if (!drag && onRep != null) {
      var best = -1;
      var dist = 26.0; // raio de toque em volta do número
      for (var i = 0; i < repMarks.length; i++) {
        final d = (xOf(repMarks[i]) - x).abs();
        if (d < dist) {
          dist = d;
          best = i;
        }
      }
      if (best >= 0) return onRep!(best);
    }
    onSeek?.call(t0 + (x / width).clamp(0.0, 1.0) * (t1 - t0));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => _tap(d.localPosition.dx, box.maxWidth),
      onHorizontalDragUpdate: onSeek == null
          ? null
          : (d) => _tap(d.localPosition.dx, box.maxWidth, drag: true),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _CurvePainter(this)),
      ),
    ),
  );
}

class _CurvePainter extends CustomPainter {
  final RepCurve c;
  _CurvePainter(this.c);

  @override
  void paint(Canvas canvas, Size size) {
    final pts = c.points.where((p) => !p.$2.isNaN).toList();
    if (pts.length < 2) return;
    final t0 = pts.first.$1, t1 = math.max(pts.last.$1, t0 + 1e-3);
    var lo = double.infinity, hi = double.negativeInfinity;
    for (final p in pts) {
      lo = math.min(lo, p.$2);
      hi = math.max(hi, p.$2);
    }
    if (hi - lo < 1e-6) hi = lo + 1;
    const top = 16.0;
    final h = size.height - top;
    Offset at(double t, double v) {
      final x = (t - t0) / (t1 - t0) * size.width;
      var y = (v - lo) / (hi - lo);
      if (!c.invert) y = 1 - y;
      return Offset(x, top + y * h);
    }

    final path = Path()..moveTo(at(pts.first.$1, pts.first.$2).dx, size.height);
    final line = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = at(pts[i].$1, pts[i].$2);
      path.lineTo(o.dx, o.dy);
      i == 0 ? line.moveTo(o.dx, o.dy) : line.lineTo(o.dx, o.dy);
    }
    path
      ..lineTo(at(pts.last.$1, pts.last.$2).dx, size.height)
      ..close();
    canvas
      ..drawPath(path, Paint()..color = c.fill)
      ..drawPath(
        line,
        Paint()
          ..color = c.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );

    for (var i = 0; i < c.repMarks.length; i++) {
      final t = c.repMarks[i];
      final near = pts.reduce(
        (a, b) => (a.$1 - t).abs() < (b.$1 - t).abs() ? a : b,
      );
      final o = at(near.$1, near.$2);
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(
            color: c.text,
            fontSize: 12,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(o.dx - tp.width / 2, o.dy - tp.height - 2));
    }

    final cur = c.cursor;
    if (cur != null && cur >= t0 && cur <= t1) {
      final x = (cur - t0) / (t1 - t0) * size.width;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = c.text.withValues(alpha: .5)
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) => true;
}

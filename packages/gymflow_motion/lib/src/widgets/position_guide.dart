import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../analysis/position_gate.dart';
import '../pose/body_landmark.dart';

/// Molde sobre a câmera: silhueta de perfil dividida em partes (cabeça,
/// tronco, braço, antebraço, coxa, canela, pé). Cada parte acende em verde
/// quando é encontrada, e os pontos detectados aparecem por cima para a
/// pessoa ver onde está se encaixando.
class PositionGuide extends StatelessWidget {
  final PositionStatus? status;

  /// Silhueta do corpo inteiro quando ainda não há status.
  final bool fullBody;

  /// Espelhar os pontos (câmera frontal).
  final bool mirror;

  const PositionGuide({
    required this.status,
    this.fullBody = true,
    this.mirror = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: _SilhouettePainter(
        status: status,
        fullBody: status?.fullBody ?? fullBody,
        mirror: mirror,
      ),
    ),
  );
}

/// Cartão com a instrução e a lista do molde.
class PositionChecklist extends StatelessWidget {
  final PositionStatus? status;
  final String fallback;

  /// Linha pequena no fim do cartão (ex.: aviso de gravação).
  final String? footnote;

  const PositionChecklist({
    required this.status,
    required this.fallback,
    this.footnote,
    super.key,
  });

  static const _labels = {
    PositionItem.head: 'Cabeça',
    PositionItem.body: 'Corpo no quadro',
    PositionItem.distance: 'Distância',
    PositionItem.view: 'De lado',
    PositionItem.hold: 'Parado',
  };

  @override
  Widget build(BuildContext context) {
    final s = status;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s?.message ?? fallback,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          if (s != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in s.items.entries)
                  _Chip(label: _labels[e.key]!, ok: e.value),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: s.progress,
                minHeight: 6,
                backgroundColor: Colors.white24,
                color: const Color(0xFF3DDC84),
              ),
            ),
          ],
          if (footnote != null) ...[
            const SizedBox(height: 8),
            Text(
              footnote!,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool ok;
  const _Chip({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: ok ? const Color(0xFF2E9E5B) : Colors.white12,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok ? Icons.check_rounded : Icons.close_rounded,
          size: 14,
          color: Colors.white,
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ],
    ),
  );
}

/// Silhueta de perfil (olhando para a direita), em partes. Coordenadas em
/// fração da altura da pessoa (0 = topo da cabeça, 1 = sola do pé),
/// proporções de 8 cabeças.
class _SilhouettePainter extends CustomPainter {
  final PositionStatus? status;
  final bool fullBody;
  final bool mirror;

  _SilhouettePainter({
    required this.status,
    required this.fullBody,
    required this.mirror,
  });

  static const _good = Color(0xFF3DDC84);

  static const _shapes = <GuidePart, List<Offset>>{
    GuidePart.head: [
      Offset(-.004, 0), Offset(.036, .01), Offset(.056, .04),
      Offset(.06, .062), // testa
      Offset(.074, .08), // nariz
      Offset(.061, .088), Offset(.062, .1), // boca
      Offset(.052, .116), // queixo
      Offset(.028, .121), Offset(.024, .142), // pescoço (frente)
      Offset(-.02, .142), Offset(-.03, .108), // nuca
      Offset(-.054, .074), Offset(-.05, .03), Offset(-.032, .008),
    ],
    GuidePart.torso: [
      Offset(-.02, .135), // nuca
      Offset(-.044, .17), Offset(-.056, .22), // costas
      Offset(-.05, .3), Offset(-.042, .38), // lombar
      Offset(-.062, .45), Offset(-.068, .5), // glúteo
      Offset(-.052, .545),
      Offset(.04, .545), Offset(.052, .48), // quadril/virilha
      Offset(.048, .41), // barriga
      Offset(.055, .31), Offset(.068, .24), // peito
      Offset(.054, .185), Offset(.032, .155), Offset(.024, .135),
    ],
    GuidePart.upperArm: [
      Offset(0, .158),
      Offset(.03, .18),
      Offset(.03, .26),
      Offset(.022, .345),
      Offset(-.022, .34),
      Offset(-.034, .26),
      Offset(-.032, .18),
    ],
    GuidePart.forearm: [
      Offset(.025, .335), Offset(.036, .4), Offset(.036, .47),
      Offset(.042, .51), Offset(.03, .562), // mão
      Offset(.004, .566), Offset(-.012, .53), Offset(-.012, .47),
      Offset(-.02, .4), Offset(-.022, .335),
    ],
    GuidePart.thigh: [
      Offset(-.062, .5),
      Offset(-.05, .62),
      Offset(-.036, .745),
      Offset(.034, .76),
      Offset(.05, .64),
      Offset(.054, .52),
    ],
    GuidePart.shin: [
      Offset(-.036, .74), Offset(-.044, .81), // panturrilha
      Offset(-.03, .94), Offset(.02, .95),
      Offset(.024, .82), Offset(.036, .755),
    ],
    GuidePart.foot: [
      Offset(-.034, .935),
      Offset(-.042, .99),
      Offset(.11, .996),
      Offset(.104, .972),
      Offset(.04, .955),
      Offset(.022, .94),
    ],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final s = status;
    // parte visível da pessoa: até os pés ou até a mão (cintura)
    final visible = fullBody ? 1.0 : .6;
    final unit = size.height * .8 / visible;
    final top = size.height * .1;
    final cx = size.width / 2;
    Offset p(Offset o) => Offset(cx + o.dx * unit, top + o.dy * unit);

    final parts =
        s?.parts ??
        {
          for (final g in fullBody ? GuidePart.values : GuidePart.upper)
            g: false,
        };
    final progress = s?.progress ?? 0;

    // ordem de desenho: braço por cima do tronco
    const order = [
      GuidePart.thigh,
      GuidePart.shin,
      GuidePart.foot,
      GuidePart.torso,
      GuidePart.head,
      GuidePart.upperArm,
      GuidePart.forearm,
    ];
    for (final part in order) {
      final ok = parts[part];
      if (ok == null) continue;
      final color = ok ? _good : Colors.white;
      final path = _smooth(_shapes[part]!.map(p).toList());
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: ok ? .22 + .2 * progress : .1),
      );
      final stroke = Paint()
        ..color = color.withValues(alpha: .95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = ok ? 3.5 : 2.5
        ..strokeCap = StrokeCap.round;
      if (ok) {
        canvas.drawPath(path, stroke);
      } else {
        for (final m in path.computeMetrics()) {
          _dash(canvas, m, stroke);
        }
      }
    }

    // seta: para onde a pessoa deve olhar
    final a = p(const Offset(.13, .07)), b = p(const Offset(.21, .07));
    final arrow = Paint()
      ..color = Colors.white.withValues(alpha: .8)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(a, b, arrow)
      ..drawLine(b, b + Offset(-unit * .025, -unit * .02), arrow)
      ..drawLine(b, b + Offset(-unit * .025, unit * .02), arrow);

    _joints(canvas, size);
  }

  /// Pontos encontrados pelo detector, sobre a imagem.
  void _joints(Canvas canvas, Size size) {
    final s = status, f = s?.frame;
    if (s == null || f == null || f.imageWidth <= 0) return;
    final sx = size.width / f.imageWidth, sy = size.height / f.imageHeight;
    Offset? at(BodyLandmark b) {
      final l = f[b];
      if (l == null || l.likelihood < .5) return null;
      final x = l.x * sx;
      return Offset(mirror ? size.width - x : x, l.y * sy);
    }

    final pts = <Offset>[
      for (final b in [
        BodyLandmark.nose,
        for (final j in BodyJoint.values)
          if (j != BodyJoint.heel && j != BodyJoint.footIndex) j.on(s.side),
      ])
        ?at(b),
    ];
    final ring = Paint()
      ..color = const Color(0xFFFFC94D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final dot = Paint()..color = Colors.white;
    for (final o in pts) {
      canvas
        ..drawCircle(o, 7, dot)
        ..drawCircle(o, 7, ring);
    }
  }

  /// Contorno fechado e suave passando pelos pontos (Catmull-Rom).
  static Path _smooth(List<Offset> pts) {
    final n = pts.length;
    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    for (var i = 0; i < n; i++) {
      final p0 = pts[(i - 1 + n) % n], p1 = pts[i];
      final p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n];
      final c1 = p1 + (p2 - p0) / 6, c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path..close();
  }

  void _dash(Canvas canvas, ui.PathMetric m, Paint paint) {
    const on = 10.0, off = 6.0;
    for (var d = 0.0; d < m.length; d += on + off) {
      canvas.drawPath(m.extractPath(d, d + on), paint);
    }
  }

  @override
  bool shouldRepaint(_SilhouettePainter o) =>
      o.status != status || o.fullBody != fullBody || o.mirror != mirror;
}
